create or replace function private.manager_dispatch_candidates(p_order_id uuid)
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
  if not public.is_manager() then raise exception 'manager_only'; end if;

  select o.serving_branch_id into v_branch
  from public.orders o where o.id=p_order_id;

  if v_branch is null then
    v_branch:=public.manager_resolve_order_branch(p_order_id);
  end if;

  if not public.is_branch_manager(v_branch) then
    raise exception 'branch_manager_required';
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
revoke all on function private.manager_dispatch_candidates(uuid) from public,anon;
grant execute on function private.manager_dispatch_candidates(uuid) to authenticated,service_role;
