create or replace function private.sync_driver_operational_status(p_driver_id uuid)
returns void
language sql
security definer
set search_path=public,pg_temp
as $$
  update public.drivers d
  set operational_status = case
    when exists(select 1 from public.assignments a where a.driver_id=p_driver_id and a.status='returning') then 'returning'::public.driver_status
    when exists(select 1 from public.assignments a where a.driver_id=p_driver_id and a.status='in_progress') then 'delivering'::public.driver_status
    when exists(select 1 from public.assignments a where a.driver_id=p_driver_id and a.status in ('offered','accepted')) then 'assigned'::public.driver_status
    when exists(select 1 from public.shifts s where s.driver_id=p_driver_id and s.status='active') then 'available'::public.driver_status
    else 'offline'::public.driver_status
  end
  where d.id=p_driver_id;
$$;
revoke all on function private.sync_driver_operational_status(uuid) from public,anon,authenticated;
