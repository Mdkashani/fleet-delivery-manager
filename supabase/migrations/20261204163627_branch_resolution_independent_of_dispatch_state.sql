-- Resolve the serving branch by geography, independently from whether that branch currently dispatches.
-- A staffed/dispatch toggle must never reroute an order to a farther branch.
create or replace function public.manager_resolve_order_branch(p_order_id uuid)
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
  if not public.is_manager() then
    raise exception 'manager_only';
  end if;

  select c.lat,c.lng
    into v_customer_lat,v_customer_lng
  from public.orders o
  join public.customers c on c.id=o.customer_id
  where o.id=p_order_id;

  if not found then
    raise exception 'order_or_customer_not_found';
  end if;
  if v_customer_lat is null or v_customer_lng is null
     or v_customer_lat not between -90 and 90
     or v_customer_lng not between -180 and 180 then
    raise exception 'customer_coordinates_required';
  end if;

  select b.id
    into v_branch
  from public.branches b
  where b.is_active
    and b.latitude is not null
    and b.longitude is not null
    and b.latitude between -90 and 90
    and b.longitude between -180 and 180
  order by (
    2*6371000*asin(sqrt(
      power(sin(radians(b.latitude-v_customer_lat)/2),2)
      + cos(radians(v_customer_lat))*cos(radians(b.latitude))
      * power(sin(radians(b.longitude-v_customer_lng)/2),2)
    ))
  ) asc
  limit 1;

  if v_branch is null then
    raise exception 'no_active_branch_with_verified_coordinates';
  end if;

  update public.orders
  set serving_branch_id=v_branch
  where id=p_order_id;

  return v_branch;
end;
$$;

revoke all on function public.manager_resolve_order_branch(uuid) from public,anon;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated;

-- The candidate endpoint is a second server-side safety boundary:
-- even if a caller bypasses the web UI, a paused branch cannot dispatch.
create or replace function public.manager_dispatch_candidates(p_order_id uuid)
returns table(
  driver_id uuid,
  driver_name text,
  phone text,
  home_branch_id uuid,
  branch_name text,
  is_home_branch boolean,
  dispatch_rank integer,
  last_dispatch_at timestamptz,
  operational_status text
)
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_branch uuid;
begin
  if not public.is_manager() then
    raise exception 'manager_only';
  end if;

  select o.serving_branch_id
    into v_branch
  from public.orders o
  where o.id=p_order_id;

  if v_branch is null then
    v_branch:=public.manager_resolve_order_branch(p_order_id);
  end if;

  if not exists(
    select 1 from public.branches b
    where b.id=v_branch and b.is_active and b.dispatch_enabled
  ) then
    raise exception 'branch_dispatch_disabled';
  end if;

  return query
  select d.id,d.full_name,d.phone,d.home_branch_id,b.name,
         true,d.dispatch_rank,d.last_dispatch_at,d.operational_status::text
  from public.drivers d
  join public.branches b on b.id=d.home_branch_id
  where d.home_branch_id=v_branch
    and d.is_active
    and d.operational_status in ('present','available')
    and exists(
      select 1 from public.shifts s
      where s.driver_id=d.id and s.status='active' and s.branch_id=v_branch
    )
  order by d.dispatch_rank asc,d.last_dispatch_at asc nulls first,d.full_name asc;
end;
$$;

revoke all on function public.manager_dispatch_candidates(uuid) from public,anon;
grant execute on function public.manager_dispatch_candidates(uuid) to authenticated;
