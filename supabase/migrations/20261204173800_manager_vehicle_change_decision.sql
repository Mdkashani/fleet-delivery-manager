create or replace function private.manager_resolve_vehicle_change(
  p_assignment_id uuid,
  p_approve boolean,
  p_vehicle_id uuid,
  p_note text
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_driver uuid;
  v_home_branch uuid;
  v_status public.assignment_status;
  v_old_vehicle uuid;
  v_driver_reason text;
begin
  if auth.uid() is null or not public.is_manager() then raise exception 'manager_only'; end if;

  select a.driver_id,d.home_branch_id,a.status,a.vehicle_id,a.vehicle_change_note
  into v_driver,v_home_branch,v_status,v_old_vehicle,v_driver_reason
  from public.assignments a
  join public.drivers d on d.id=a.driver_id
  where a.id=p_assignment_id and a.vehicle_change_requested
  for update of a,d;
  if not found then raise exception 'vehicle_change_request_not_found'; end if;
  if not public.is_branch_manager(v_home_branch) then raise exception 'driver_home_branch_manager_required'; end if;
  if v_status not in ('offered','accepted') then raise exception 'vehicle_change_not_allowed_after_route_start'; end if;

  if p_approve then
    if p_vehicle_id is null then raise exception 'replacement_vehicle_required'; end if;
    if not exists(
      select 1 from public.vehicles v
      where v.id=p_vehicle_id and v.driver_id=v_driver and v.is_active
    ) then raise exception 'replacement_vehicle_not_owned_by_driver'; end if;
    update public.assignments
    set vehicle_id=p_vehicle_id,vehicle_change_requested=false,vehicle_change_note=null
    where id=p_assignment_id;
  else
    if nullif(trim(coalesce(p_note,'')),'') is null then raise exception 'rejection_note_required'; end if;
    update public.assignments
    set vehicle_change_requested=false
    where id=p_assignment_id;
  end if;

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(
    auth.uid(),v_driver,p_assignment_id,
    case when p_approve then 'manager_approved_vehicle_change' else 'manager_rejected_vehicle_change' end,
    jsonb_build_object(
      'old_vehicle_id',v_old_vehicle,
      'new_vehicle_id',case when p_approve then p_vehicle_id else v_old_vehicle end,
      'driver_reason',v_driver_reason,
      'manager_note',nullif(trim(coalesce(p_note,'')),'')
    )
  );
end;
$$;
revoke all on function private.manager_resolve_vehicle_change(uuid,boolean,uuid,text) from public,anon;
grant execute on function private.manager_resolve_vehicle_change(uuid,boolean,uuid,text) to authenticated,service_role;

create or replace function public.manager_resolve_vehicle_change(
  p_assignment_id uuid,
  p_approve boolean,
  p_vehicle_id uuid,
  p_note text
)
returns void
language sql
security invoker
set search_path=public,private,pg_temp
as $$ select private.manager_resolve_vehicle_change($1,$2,$3,$4); $$;
revoke all on function public.manager_resolve_vehicle_change(uuid,boolean,uuid,text) from public,anon;
grant execute on function public.manager_resolve_vehicle_change(uuid,boolean,uuid,text) to authenticated,service_role;
