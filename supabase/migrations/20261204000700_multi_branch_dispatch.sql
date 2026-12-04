-- Multi-branch dispatch: primary branch ownership with cross-branch support.
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  phone text not null default '1899',
  maps_url text not null,
  latitude double precision check(latitude is null or latitude between -90 and 90),
  longitude double precision check(longitude is null or longitude between -180 and 180),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check ((latitude is null) = (longitude is null))
);

-- The preceding geofence migration created branches with a legacy schema.
-- Extend it before seeding, and allow the second branch to await verified coordinates.
alter table public.branches
  add column if not exists code text,
  add column if not exists phone text not null default '1899',
  add column if not exists maps_url text not null default '';
alter table public.branches alter column latitude drop not null;
alter table public.branches alter column longitude drop not null;
update public.branches
set code=case when name='شعبه اول' then 'branch_1'
              when name='شعبه دوم' then 'branch_2'
              else code end
where code is null;
create unique index if not exists branches_code_uidx on public.branches(code);

insert into public.branches(code,name,phone,maps_url)
values
 ('branch_1','شعبه اول','1899','https://maps.app.goo.gl/wpAxiBr3NA1zk2yx7?g_st=ac'),
 ('branch_2','شعبه دوم','1899','https://maps.app.goo.gl/GMxdCGYjzLxBFGSJ8?g_st=ac')
on conflict(code) do update set name=excluded.name,phone=excluded.phone,maps_url=excluded.maps_url;

alter table public.drivers add column if not exists home_branch_id uuid references public.branches(id);
alter table public.orders add column if not exists serving_branch_id uuid references public.branches(id);
alter table public.assignments add column if not exists dispatch_branch_id uuid references public.branches(id);

alter table public.branches enable row level security;
drop policy if exists "branches manager read" on public.branches;
drop policy if exists "branches manager write" on public.branches;
create policy "branches manager read" on public.branches for select to authenticated using ((select public.is_manager()));
create policy "branches manager write" on public.branches for all to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
grant select,insert,update,delete on public.branches to authenticated;

create index if not exists drivers_branch_queue_idx
 on public.drivers(home_branch_id,is_active,operational_status,dispatch_rank,last_dispatch_at);
create index if not exists orders_serving_branch_idx on public.orders(serving_branch_id);
create index if not exists assignments_dispatch_branch_idx on public.assignments(dispatch_branch_id);

-- Resolve the serving branch by the closest branch location to the customer's saved coordinates.
-- Returns NULL until branch coordinates are configured; no guessed locations are used.
create or replace function public.manager_resolve_order_branch(p_order_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_customer_lat double precision; declare v_customer_lng double precision; declare v_branch uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select c.lat,c.lng into v_customer_lat,v_customer_lng
 from public.orders o join public.customers c on c.id=o.customer_id where o.id=p_order_id;
 if v_customer_lat is null or v_customer_lng is null then
   raise exception 'customer_coordinates_required';
 end if;
 select b.id into v_branch
 from public.branches b
 where b.is_active and b.latitude is not null and b.longitude is not null
 order by (2*6371000*asin(sqrt(
   power(sin(radians(b.latitude-v_customer_lat)/2),2)+
   cos(radians(v_customer_lat))*cos(radians(b.latitude))*power(sin(radians(b.longitude-v_customer_lng)/2),2)
 ))) asc
 limit 1;
 if v_branch is null then raise exception 'branch_coordinates_not_configured'; end if;
 update public.orders set serving_branch_id=v_branch where id=p_order_id;
 return v_branch;
end $$;
revoke all on function public.manager_resolve_order_branch(uuid) from public;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated;

-- Candidate list is advisory only. The manager still chooses the driver manually.
-- Drivers from the serving branch appear first; available drivers from other branches are support.
create or replace function public.manager_dispatch_candidates(p_order_id uuid)
returns table(
 driver_id uuid, driver_name text, phone text, home_branch_id uuid,
 branch_name text, is_home_branch boolean, dispatch_rank integer,
 last_dispatch_at timestamptz, operational_status text
)
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_branch uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select o.serving_branch_id into v_branch from public.orders o where o.id=p_order_id;
 if v_branch is null then v_branch:=public.manager_resolve_order_branch(p_order_id); end if;
 return query
 select d.id,d.full_name,d.phone,d.home_branch_id,b.name,
   d.home_branch_id=v_branch,d.dispatch_rank,d.last_dispatch_at,d.operational_status::text
 from public.drivers d
 left join public.branches b on b.id=d.home_branch_id
 where d.is_active and d.operational_status in ('present','available')
 order by (d.home_branch_id=v_branch) desc nulls last,
   d.dispatch_rank asc,d.last_dispatch_at asc nulls first,d.full_name asc;
end $$;
revoke all on function public.manager_dispatch_candidates(uuid) from public;
grant execute on function public.manager_dispatch_candidates(uuid) to authenticated;

-- Keep branch attribution on the assignment for audit and settlement reporting.
