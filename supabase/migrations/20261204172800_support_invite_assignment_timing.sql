-- A support invitation is only consumed after the invited driver accepts the actual assignment.
drop trigger if exists assignment_stops_mark_support_assigned on public.assignment_stops;
drop function if exists public.mark_support_invitation_assigned_from_stop();

-- Restore any invitation that an older trigger prematurely marked assigned while its assignment is still only offered.
update public.branch_support_request_drivers i
set status='accepted'
from public.branch_support_requests r
where r.id=i.request_id
  and i.status='assigned'
  and exists(
    select 1
    from public.assignments a
    join public.assignment_stops st on st.assignment_id=a.id
    where a.driver_id=i.driver_id
      and a.dispatch_branch_id=r.source_branch_id
      and r.target_branch_id=(select d.home_branch_id from public.drivers d where d.id=i.driver_id)
      and r.order_id=st.order_id
      and a.status='offered'
  );

create or replace function private.driver_respond_assignment(
  p_assignment_id uuid,
  p_accept boolean,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_driver uuid;
  v_status public.assignment_status;
  v_home_branch uuid;
  v_dispatch_branch uuid;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;

  select status,dispatch_branch_id into v_status,v_dispatch_branch
  from public.assignments
  where id=p_assignment_id and driver_id=v_driver
  for update;
  if not found then raise exception 'assignment_not_found'; end if;
  if v_status<>'offered' then raise exception 'assignment_not_offered'; end if;

  select home_branch_id into v_home_branch
  from public.drivers where id=v_driver and is_active;
  if v_home_branch is null then raise exception 'driver_home_branch_not_configured'; end if;

  if p_accept then
    if not exists(select 1 from public.shifts where driver_id=v_driver and status='active' and branch_id=v_home_branch) then
      raise exception 'active_shift_required_to_accept';
    end if;
    update public.assignments
    set status='accepted',accepted_at=now()
    where id=p_assignment_id and driver_id=v_driver;

    if v_home_branch<>v_dispatch_branch then
      update public.branch_support_request_drivers i
      set status='assigned',responded_at=coalesce(i.responded_at,now())
      from public.branch_support_requests r
      where i.driver_id=v_driver
        and i.status in ('accepted','assigned')
        and r.id=i.request_id
        and r.status='approved'
        and r.source_branch_id=v_dispatch_branch
        and r.target_branch_id=v_home_branch
        and r.order_id in (
          select st.order_id from public.assignment_stops st where st.assignment_id=p_assignment_id
        );
      if not found then raise exception 'accepted_support_invitation_required_for_assignment'; end if;
    end if;
  else
    if nullif(trim(coalesce(p_reason,'')),'') is null then
      raise exception 'decline_reason_required';
    end if;
    update public.assignments
    set status='cancelled'
    where id=p_assignment_id and driver_id=v_driver;

    update public.orders o
    set status='ready'
    from public.assignment_stops st
    where st.assignment_id=p_assignment_id
      and st.order_id=o.id
      and o.status='assigned';
  end if;

  perform private.sync_driver_operational_status(v_driver);

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(
    auth.uid(),v_driver,p_assignment_id,
    case when p_accept then 'assignment_accepted' else 'assignment_declined' end,
    jsonb_build_object('reason',nullif(trim(coalesce(p_reason,'')),''))
  );
end;
$$;

create or replace function private.manager_mark_support_driver_assigned(
  p_invitation_id uuid,
  p_assignment_id uuid
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_request public.branch_support_requests%rowtype;
  v_driver uuid;
begin
  if not public.is_manager() then raise exception 'manager_only'; end if;

  select r into v_request
  from public.branch_support_requests r
  join public.branch_support_request_drivers s on s.request_id=r.id
  where s.id=p_invitation_id and s.status in ('accepted','assigned')
  for update of s;
  if not found then raise exception 'accepted_support_invitation_required'; end if;

  select driver_id into v_driver
  from public.branch_support_request_drivers
  where id=p_invitation_id and status in ('accepted','assigned');

  if not public.is_branch_manager(v_request.source_branch_id) then
    raise exception 'source_branch_manager_required';
  end if;

  if not exists(
    select 1 from public.assignments a
    join public.assignment_stops st on st.assignment_id=a.id
    where a.id=p_assignment_id
      and a.driver_id=v_driver
      and a.dispatch_branch_id=v_request.source_branch_id
      and st.order_id=v_request.order_id
      and a.status in ('accepted','in_progress','returning','completed')
  ) then raise exception 'accepted_assignment_required_to_consume_support_invitation'; end if;

  update public.branch_support_request_drivers
  set status='assigned',responded_at=coalesce(responded_at,now())
  where id=p_invitation_id and status in ('accepted','assigned');
end;
$$;
