-- Branch-level dispatch activation and the Tehranpars branch.
alter table public.branches
  add column if not exists dispatch_enabled boolean not null default true;

insert into public.branches(code,name,phone,maps_url,is_active,dispatch_enabled)
values ('tehranpars','شعبه تهران‌پارس','1899','',true,false)
on conflict(code) do nothing;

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
 where b.is_active and b.dispatch_enabled and b.latitude is not null and b.longitude is not null
 order by (2*6371000*asin(sqrt(
   power(sin(radians(b.latitude-v_customer_lat)/2),2)+
   cos(radians(v_customer_lat))*cos(radians(b.latitude))*power(sin(radians(b.longitude-v_customer_lng)/2),2)
 ))) asc
 limit 1;
 if v_branch is null then raise exception 'no_dispatch_branch_with_verified_coordinates'; end if;
 update public.orders set serving_branch_id=v_branch where id=p_order_id;
 return v_branch;
end $$;
revoke all on function public.manager_resolve_order_branch(uuid) from public;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated;

create or replace function public.guard_assignment_dispatch_branch()
returns trigger
language plpgsql
set search_path=public,pg_temp
as $$
begin
 if new.dispatch_branch_id is null or not exists (
   select 1 from public.branches b
   where b.id=new.dispatch_branch_id and b.is_active and b.dispatch_enabled
 ) then
   raise exception 'branch_dispatch_disabled';
 end if;
 return new;
end $$;
drop trigger if exists assignments_dispatch_branch_enabled on public.assignments;
create trigger assignments_dispatch_branch_enabled
before insert or update of dispatch_branch_id on public.assignments
for each row execute function public.guard_assignment_dispatch_branch();
