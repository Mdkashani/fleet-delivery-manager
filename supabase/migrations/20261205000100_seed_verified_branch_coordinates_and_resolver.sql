-- Seed the two verified branch geofences and keep Tehranpars disabled for dispatch.
-- A disabled branch must not block automatic branch resolution for dispatch-enabled branches.
update public.branches
set code='branch_1'
where name='شعبه اول' and code is null;

insert into public.branches(code,name,phone,maps_url,latitude,longitude,radius_m,is_active,dispatch_enabled)
values('branch_1','شعبه اول','1899','',35.6939722,51.4885794,180,true,true)
on conflict(code) do update
set name=excluded.name,
    phone=excluded.phone,
    latitude=excluded.latitude,
    longitude=excluded.longitude,
    radius_m=excluded.radius_m,
    is_active=true,
    dispatch_enabled=true;

update public.branches
set name='شعبه تهران‌پارس (قدیمی)',is_active=false,dispatch_enabled=false
where code='tehranpars';

update public.branches
set code='branch_2'
where name='شعبه دوم' and code is null;

insert into public.branches(code,name,phone,maps_url,latitude,longitude,radius_m,is_active,dispatch_enabled)
values('branch_2','شعبه تهران‌پارس','1899','',35.726777,51.522479,180,true,false)
on conflict(code) do update
set name=excluded.name,
    phone=excluded.phone,
    latitude=excluded.latitude,
    longitude=excluded.longitude,
    radius_m=excluded.radius_m,
    is_active=true,
    dispatch_enabled=false;

-- Older migrations also seeded a duplicate row under code=tehranpars.
-- Keep it inactive and move known branch references to the canonical branch_2 row.
do $$
declare
  v_branch2 uuid;
  v_legacy uuid;
begin
  select id into v_branch2 from public.branches where code='branch_2';
  select id into v_legacy from public.branches where code='tehranpars';
  if v_branch2 is not null and v_legacy is not null and v_branch2<>v_legacy then
    update public.drivers set home_branch_id=v_branch2 where home_branch_id=v_legacy;
    update public.orders set serving_branch_id=v_branch2 where serving_branch_id=v_legacy;
    update public.shifts set branch_id=v_branch2 where branch_id=v_legacy;
    update public.branch_support_requests set source_branch_id=v_branch2 where source_branch_id=v_legacy;
    update public.branch_support_requests set target_branch_id=v_branch2 where target_branch_id=v_legacy;
    update public.branches
      set is_active=false,dispatch_enabled=false
      where id=v_legacy;
  end if;
end;
$$;

-- Only complete, dispatch-enabled branches participate in order ownership resolution.
create or replace function private.manager_resolve_order_branch(p_order_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_customer_lat double precision;
  v_customer_lng double precision;
  v_branch uuid;
begin
  if not public.is_manager() then raise exception 'manager_only'; end if;

  select c.lat,c.lng into v_customer_lat,v_customer_lng
  from public.orders o
  join public.customers c on c.id=o.customer_id
  where o.id=p_order_id;

  if not found then raise exception 'order_or_customer_not_found'; end if;
  if v_customer_lat is null or v_customer_lng is null
     or v_customer_lat not between -90 and 90
     or v_customer_lng not between -180 and 180 then
    raise exception 'customer_coordinates_required';
  end if;

  if exists(
    select 1 from public.branches b
    where b.is_active and coalesce(b.dispatch_enabled,true)
      and (b.latitude is null or b.longitude is null
        or b.latitude not between -90 and 90
        or b.longitude not between -180 and 180)
  ) then
    raise exception 'active_dispatch_branch_coordinates_incomplete';
  end if;

  select b.id into v_branch
  from public.branches b
  where b.is_active and coalesce(b.dispatch_enabled,true)
  order by (
    2*6371000*asin(sqrt(
      power(sin(radians(b.latitude-v_customer_lat)/2),2)
      + cos(radians(v_customer_lat))*cos(radians(b.latitude))
      * power(sin(radians(b.longitude-v_customer_lng)/2),2)
    ))
  ) asc
  limit 1;

  if v_branch is null then raise exception 'no_dispatch_branch_with_verified_coordinates'; end if;
  update public.orders set serving_branch_id=v_branch where id=p_order_id;
  return v_branch;
end;
$$;
revoke all on function private.manager_resolve_order_branch(uuid) from public,anon;
grant execute on function private.manager_resolve_order_branch(uuid) to authenticated,service_role;

create or replace function public.manager_resolve_order_branch(p_order_id uuid)
returns uuid
language sql
security invoker
set search_path=public,private,pg_temp
as $$ select private.manager_resolve_order_branch($1); $$;
revoke all on function public.manager_resolve_order_branch(uuid) from public,anon;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated,service_role;
