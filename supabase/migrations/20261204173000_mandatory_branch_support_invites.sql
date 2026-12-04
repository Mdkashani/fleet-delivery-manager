-- Branch-manager approval makes a cross-branch support call mandatory for the invited driver.
alter table public.branch_support_request_drivers
  add column if not exists cancelled_by uuid references public.profiles(id),
  add column if not exists cancelled_at timestamptz,
  add column if not exists cancel_reason text;

alter table public.branch_support_request_drivers
  drop constraint if exists branch_support_request_drivers_status_check;
alter table public.branch_support_request_drivers
  add constraint branch_support_request_drivers_status_check
  check (status = any(array['invited','accepted','declined','expired','assigned','cancelled']::text[]));

-- The driver's own branch manager, not the requesting branch manager, controls cancellation.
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
  v_status public.assignment_status;
begin
  if auth.uid() is null or not public.is_manager() then raise exception 'manager_only'; end if;
  if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'cancellation_reason_required'; end if;

  select a.driver_id,d.home_branch_id,a.status
  into v_driver,v_home_branch,v_status
  from public.assignments a
  join public.drivers d on d.id=a.driver_id
  where a.id=p_assignment_id
  for update of a,d;
  if not found then raise exception 'assignment_not_found'; end if;
  if not public.is_branch_manager(v_home_branch) then raise exception 'driver_home_branch_manager_required'; end if;
  if v_status<>'offered' then raise exception 'only_offered_assignment_can_be_cancelled'; end if;

  update public.assignments set status='cancelled' where id=p_assignment_id;
  update public.orders o
  set status='ready'
  from public.assignment_stops s
  where s.assignment_id=p_assignment_id and s.order_id=o.id and o.status='assigned';

  perform private.sync_driver_operational_status(v_driver);
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,p_assignment_id,'manager_cancelled_offer',jsonb_build_object('reason',trim(p_reason),'driver_home_branch_id',v_home_branch));
end;
$$;

-- An out-of-branch driver may acknowledge the mandatory assignment, but cannot decline it.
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

  if not p_accept and v_home_branch<>v_dispatch_branch then
    raise exception 'support_assignment_cannot_be_declined_by_driver';
  end if;

  if p_accept then
    if not exists(select 1 from public.shifts where driver_id=v_driver and status='active' and branch_id=v_home_branch) then
      raise exception 'active_shift_required_to_accept';
    end if;
    update public.assignments set status='accepted',accepted_at=now()
    where id=p_assignment_id and driver_id=v_driver;

    if v_home_branch<>v_dispatch_branch then
      update public.branch_support_request_drivers i
      set status='assigned',responded_at=coalesce(i.responded_at,now())
      from public.branch_support_requests r
      where i.driver_id=v_driver
        and i.status='accepted'
        and r.id=i.request_id and r.status='approved'
        and r.source_branch_id=v_dispatch_branch
        and r.target_branch_id=v_home_branch
        and r.order_id in (select st.order_id from public.assignment_stops st where st.assignment_id=p_assignment_id);
      if not found then raise exception 'approved_support_invitation_required_for_assignment'; end if;
    end if;
  else
    if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'decline_reason_required'; end if;
    update public.assignments set status='cancelled' where id=p_assignment_id and driver_id=v_driver;
    update public.orders o
    set status='ready'
    from public.assignment_stops st
    where st.assignment_id=p_assignment_id and st.order_id=o.id and o.status='assigned';
  end if;

  perform private.sync_driver_operational_status(v_driver);
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,p_assignment_id,
    case when p_accept then 'assignment_accepted' else 'assignment_declined' end,
    jsonb_build_object('reason',nullif(trim(coalesce(p_reason,'')),''),'mandatory_support_assignment',v_home_branch<>v_dispatch_branch));
end;
$$;

-- Once the target branch manager approves the request, selected drivers are treated as approved participants.
create or replace function private.manager_invite_support_drivers(
  p_request_id uuid,
  p_driver_ids uuid[]
)
returns integer
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_req public.branch_support_requests%rowtype;
  v_id uuid;
  v_count integer:=0;
  v_existing integer:=0;
  v_changed integer;
begin
  if not public.is_manager() then raise exception 'manager_only'; end if;
  select * into v_req from public.branch_support_requests where id=p_request_id for update;
  if not found or v_req.status<>'approved' then raise exception 'support_not_approved'; end if;
  if not public.is_branch_manager(v_req.source_branch_id) then raise exception 'source_branch_manager_required'; end if;
  if coalesce(cardinality(p_driver_ids),0)=0 then raise exception 'drivers_required'; end if;
  if (select count(*) from unnest(p_driver_ids) x) <> (select count(distinct x) from unnest(p_driver_ids) x) then
    raise exception 'duplicate_driver_ids';
  end if;

  select count(*)::integer into v_existing
  from public.branch_support_request_drivers
  where request_id=p_request_id and status in ('invited','accepted','assigned');
  if v_existing+cardinality(p_driver_ids)>v_req.requested_driver_count then raise exception 'too_many_drivers'; end if;

  foreach v_id in array p_driver_ids loop
    if not exists(
      select 1 from public.drivers d
      join public.shifts s on s.driver_id=d.id
      where d.id=v_id and d.home_branch_id=v_req.target_branch_id and d.is_active
        and d.operational_status in ('present','available')
        and s.status='active' and s.branch_id=v_req.target_branch_id
    ) then raise exception 'driver_not_available_in_target_home_branch'; end if;

    insert into public.branch_support_request_drivers(request_id,driver_id,status,responded_at)
    values(p_request_id,v_id,'accepted',now())
    on conflict(request_id,driver_id) do update
      set status='accepted',invited_at=now(),responded_at=now(),cancelled_by=null,cancelled_at=null,cancel_reason=null
      where public.branch_support_request_drivers.status in ('declined','expired','cancelled');
    get diagnostics v_changed = row_count;
    v_count:=v_count+v_changed;
  end loop;
  return v_count;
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

  select * into v_request
  from public.branch_support_requests
  where id=v_request_id
  for update;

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
    if v_assignment_status<>'offered' then
      raise exception 'support_assignment_already_accepted_or_started';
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
revoke all on function private.manager_cancel_support_invitation(uuid,text) from public,anon;
grant execute on function private.manager_cancel_support_invitation(uuid,text) to authenticated,service_role;

create or replace function public.manager_cancel_support_invitation(p_invitation_id uuid,p_reason text)
returns void
language sql
security invoker
set search_path=public,private,pg_temp
as $$ select private.manager_cancel_support_invitation($1,$2); $$;
revoke all on function public.manager_cancel_support_invitation(uuid,text) from public,anon;
grant execute on function public.manager_cancel_support_invitation(uuid,text) to authenticated,service_role;

-- Drivers cannot approve/reject the support request themselves; that decision belongs to their branch manager.
revoke all on function public.driver_respond_branch_support(uuid,boolean) from public,anon,authenticated;
revoke all on function private.driver_respond_branch_support(uuid,boolean) from public,anon,authenticated;
