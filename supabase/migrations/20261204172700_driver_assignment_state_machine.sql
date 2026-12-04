-- Centralize driver availability transitions and make assignment decline/cancellation reversible.
create or replace function private.sync_driver_operational_status(p_driver_id uuid)
returns void
language sql
security definer
set search_path=public,pg_temp
as $$
  update public.drivers d
  set operational_status = case
    when exists(select 1 from public.assignments a where a.driver_id=p_driver_id and a.status='returning') then 'returning'::public.driver_status
    when exists(select 1 from public.assignments a where a.driver_id=p_driver_id and a.status in ('accepted','in_progress')) then 'delivering'::public.driver_status
    when exists(select 1 from public.assignments a where a.driver_id=p_driver_id and a.status='offered') then 'assigned'::public.driver_status
    when exists(select 1 from public.shifts s where s.driver_id=p_driver_id and s.status='active') then 'available'::public.driver_status
    else 'offline'::public.driver_status
  end
  where d.id=p_driver_id;
$$;
revoke all on function private.sync_driver_operational_status(uuid) from public,anon,authenticated;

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
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;

  select status into v_status
  from public.assignments
  where id=p_assignment_id and driver_id=v_driver
  for update;
  if not found then raise exception 'assignment_not_found'; end if;
  if v_status<>'offered' then raise exception 'assignment_not_offered'; end if;

  if p_accept then
    if not exists(select 1 from public.shifts where driver_id=v_driver and status='active') then
      raise exception 'active_shift_required_to_accept';
    end if;
    update public.assignments
    set status='accepted',accepted_at=now()
    where id=p_assignment_id and driver_id=v_driver;
  else
    if nullif(trim(coalesce(p_reason,'')),'') is null then
      raise exception 'decline_reason_required';
    end if;
    update public.assignments
    set status='cancelled'
    where id=p_assignment_id and driver_id=v_driver;

    update public.orders o
    set status='ready'
    from public.assignment_stops s
    where s.assignment_id=p_assignment_id
      and s.order_id=o.id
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

create or replace function private.driver_update_stop(
  p_stop_id uuid,
  p_status text,
  p_reason text default null,
  p_driver_note text default null,
  p_lat double precision default null,
  p_lng double precision default null
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_driver uuid;
  v_assignment uuid;
  v_order_id uuid;
  v_current public.stop_status;
  v_order integer;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_status not in ('arrived','delivered','failed') then raise exception 'invalid_stop_status'; end if;

  select s.assignment_id,s.status,s.stop_order,s.order_id
  into v_assignment,v_current,v_order,v_order_id
  from public.assignment_stops s
  join public.assignments a on a.id=s.assignment_id
  where s.id=p_stop_id
    and a.driver_id=v_driver
    and a.status in ('accepted','in_progress')
  for update of s;
  if not found then raise exception 'active_stop_not_found'; end if;

  if exists(
    select 1 from public.assignment_stops prior
    where prior.assignment_id=v_assignment
      and prior.stop_order<v_order
      and prior.status not in ('delivered','failed','skipped')
  ) then raise exception 'complete_previous_stop_first'; end if;

  if p_status='arrived' and v_current<>'pending' then raise exception 'stop_not_pending'; end if;
  if p_status in ('delivered','failed') and v_current<>'arrived' then raise exception 'arrival_required'; end if;
  if p_status='failed' and nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'failure_reason_required'; end if;
  if p_status='delivered' and (p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180) then
    raise exception 'delivery_gps_required';
  end if;

  update public.assignment_stops
  set status=p_status::public.stop_status,
      arrived_at=case when p_status='arrived' then now() else arrived_at end,
      delivered_at=case when p_status='delivered' then now() else delivered_at end,
      delivered_lat=case when p_status='delivered' then p_lat else delivered_lat end,
      delivered_lng=case when p_status='delivered' then p_lng else delivered_lng end,
      failure_reason=case when p_status='failed' then trim(p_reason) else failure_reason end,
      driver_note=coalesce(nullif(trim(coalesce(p_driver_note,'')),''),driver_note)
  where id=p_stop_id;

  update public.orders
  set status=case when p_status='delivered' then 'delivered'
                  when p_status='failed' then 'ready'
                  else 'in_delivery' end
  where id=v_order_id;

  update public.assignments
  set status='in_progress'
  where id=v_assignment and status='accepted';

  perform private.sync_driver_operational_status(v_driver);

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data,lat,lng)
  values(
    auth.uid(),v_driver,v_assignment,'stop_'||p_status,
    jsonb_build_object('stop_id',p_stop_id,'order_id',v_order_id,'reason',nullif(trim(coalesce(p_reason,'')),'')),
    p_lat,p_lng
  );
end;
$$;

create or replace function private.driver_start_return(p_assignment_id uuid)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_driver uuid;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  perform 1 from public.assignments
  where id=p_assignment_id and driver_id=v_driver and status in ('accepted','in_progress')
  for update;
  if not found then raise exception 'assignment_not_active'; end if;
  if exists(
    select 1 from public.assignment_stops
    where assignment_id=p_assignment_id and status not in ('delivered','failed','skipped')
  ) then raise exception 'stops_not_resolved'; end if;

  update public.assignments set status='returning',returned_at=now()
  where id=p_assignment_id and driver_id=v_driver;
  perform private.sync_driver_operational_status(v_driver);
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type)
  values(auth.uid(),v_driver,p_assignment_id,'return_started');
end;
$$;

create or replace function private.driver_finish_assignment(
  p_assignment_id uuid,
  p_lat double precision,
  p_lng double precision
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_driver uuid;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'return_gps_required';
  end if;
  perform 1 from public.assignments
  where id=p_assignment_id and driver_id=v_driver and status='returning'
  for update;
  if not found then raise exception 'assignment_not_returning'; end if;

  update public.assignments
  set status='completed',completed_at=now()
  where id=p_assignment_id and driver_id=v_driver and status='returning';
  perform private.sync_driver_operational_status(v_driver);

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,p_assignment_id,'assignment_completed','{}'::jsonb,p_lat,p_lng);
end;
$$;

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
  v_branch uuid;
  v_status public.assignment_status;
begin
  if auth.uid() is null or not public.is_manager() then raise exception 'manager_only'; end if;
  if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'cancellation_reason_required'; end if;

  select driver_id,dispatch_branch_id,status
  into v_driver,v_branch,v_status
  from public.assignments
  where id=p_assignment_id
  for update;
  if not found then raise exception 'assignment_not_found'; end if;
  if not public.is_branch_manager(v_branch) then raise exception 'source_branch_manager_required'; end if;
  if v_status<>'offered' then raise exception 'only_offered_assignment_can_be_cancelled'; end if;

  update public.assignments
  set status='cancelled'
  where id=p_assignment_id;

  update public.orders o
  set status='ready'
  from public.assignment_stops s
  where s.assignment_id=p_assignment_id
    and s.order_id=o.id
    and o.status='assigned';

  perform private.sync_driver_operational_status(v_driver);

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,p_assignment_id,'manager_cancelled_offer',jsonb_build_object('reason',trim(p_reason)));
end;
$$;
revoke all on function private.manager_cancel_offered_assignment(uuid,text) from public,anon;
grant execute on function private.manager_cancel_offered_assignment(uuid,text) to authenticated,service_role;

create or replace function public.manager_cancel_offered_assignment(
  p_assignment_id uuid,
  p_reason text
)
returns void
language sql
security invoker
set search_path=public,private,pg_temp
as $$
  select private.manager_cancel_offered_assignment($1,$2);
$$;
revoke all on function public.manager_cancel_offered_assignment(uuid,text) from public,anon;
grant execute on function public.manager_cancel_offered_assignment(uuid,text) to authenticated,service_role;
