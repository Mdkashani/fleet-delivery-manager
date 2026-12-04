-- A driver's home-branch manager may cancel an offered or acknowledged assignment before the route starts.
create or replace function private.manager_cancel_offered_assignment(
  p_assignment_id uuid,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_driver uuid;
  v_home_branch uuid;
  v_dispatch_branch uuid;
  v_status public.assignment_status;
begin
  if auth.uid() is null or not public.is_manager() then raise exception 'manager_only'; end if;
  if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'cancellation_reason_required'; end if;

  select a.driver_id,d.home_branch_id,a.dispatch_branch_id,a.status
  into v_driver,v_home_branch,v_dispatch_branch,v_status
  from public.assignments a
  join public.drivers d on d.id=a.driver_id
  where a.id=p_assignment_id
  for update of a,d;
  if not found then raise exception 'assignment_not_found'; end if;
  if not public.is_branch_manager(v_home_branch) then raise exception 'driver_home_branch_manager_required'; end if;
  if v_status not in ('offered','accepted') then raise exception 'assignment_already_started_or_finished'; end if;
  if exists(
    select 1 from public.assignment_stops
    where assignment_id=p_assignment_id and status<>'pending'
  ) then raise exception 'assignment_route_already_started'; end if;

  update public.assignments set status='cancelled' where id=p_assignment_id;
  update public.orders o
  set status='ready'
  from public.assignment_stops s
  where s.assignment_id=p_assignment_id and s.order_id=o.id and o.status='assigned';

  -- A support driver remains approved for the support request unless their home-branch manager cancels that invitation separately.
  update public.branch_support_request_drivers i
  set status='accepted'
  from public.branch_support_requests r
  join public.assignment_stops st on st.order_id=r.order_id
  where st.assignment_id=p_assignment_id
    and i.request_id=r.id
    and i.driver_id=v_driver
    and i.status='assigned'
    and r.source_branch_id=v_dispatch_branch
    and r.target_branch_id=v_home_branch;

  perform private.sync_driver_operational_status(v_driver);
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,p_assignment_id,'manager_cancelled_offer',
    jsonb_build_object('reason',trim(p_reason),'driver_home_branch_id',v_home_branch,'dispatch_branch_id',v_dispatch_branch));
end;
$$;

create or replace function private.manager_cancel_support_invitation(
  p_invitation_id uuid,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_driver uuid;
  v_home_branch uuid;
  v_request public.branch_support_requests%rowtype;
  v_status text;
  v_request_id uuid;
  v_assignment_id uuid;
  v_assignment_status public.assignment_status;
begin
  if auth.uid() is null or not public.is_manager() then raise exception 'manager_only'; end if;
  if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'cancellation_reason_required'; end if;

  select i.driver_id,i.status,i.request_id
  into v_driver,v_status,v_request_id
  from public.branch_support_request_drivers i
  where i.id=p_invitation_id
  for update;
  if not found then raise exception 'support_invitation_not_found'; end if;

  select * into v_request from public.branch_support_requests where id=v_request_id for update;
  select home_branch_id into v_home_branch from public.drivers where id=v_driver;
  if not public.is_branch_manager(v_home_branch) then raise exception 'driver_home_branch_manager_required'; end if;
  if v_status not in ('accepted','invited') then raise exception 'support_invitation_not_cancellable'; end if;

  select a.id,a.status into v_assignment_id,v_assignment_status
  from public.assignments a
  join public.assignment_stops st on st.assignment_id=a.id
  where a.driver_id=v_driver
    and a.dispatch_branch_id=v_request.source_branch_id
    and st.order_id=v_request.order_id
    and a.status in ('offered','accepted','in_progress','returning')
  order by a.created_at desc
  limit 1
  for update of a;

  if v_assignment_id is not null then
    if v_assignment_status not in ('offered','accepted') then
      raise exception 'support_assignment_already_started';
    end if;
    perform private.manager_cancel_offered_assignment(v_assignment_id,p_reason);
  end if;

  update public.branch_support_request_drivers
  set status='cancelled',cancelled_by=auth.uid(),cancelled_at=now(),cancel_reason=trim(p_reason)
  where id=p_invitation_id;

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,v_assignment_id,'manager_cancelled_support_invitation',
    jsonb_build_object('invitation_id',p_invitation_id,'request_id',v_request.id,'reason',trim(p_reason)));
end;
$$;
