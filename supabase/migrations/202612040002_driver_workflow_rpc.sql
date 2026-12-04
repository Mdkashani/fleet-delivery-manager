-- Driver-side workflow RPCs. All transitions are checked against the authenticated driver's own records.
create or replace function public.driver_respond_assignment(p_assignment_id uuid, p_accept boolean, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_driver uuid;
declare v_status public.assignment_status;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  select status into v_status from public.assignments
   where id = p_assignment_id and driver_id = v_driver for update;
  if not found then raise exception 'assignment_not_found'; end if;
  if v_status <> 'offered' then raise exception 'assignment_not_offered'; end if;
  if p_accept then
    update public.assignments set status='accepted', accepted_at=now()
     where id=p_assignment_id and driver_id=v_driver;
  else
    if nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'decline_reason_required'; end if;
    update public.assignments set status='cancelled'
     where id=p_assignment_id and driver_id=v_driver;
  end if;
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,p_assignment_id,
    case when p_accept then 'assignment_accepted' else 'assignment_declined' end,
    jsonb_build_object('reason',nullif(trim(coalesce(p_reason,'')),'')));
end;
$$;

create or replace function public.driver_update_stop(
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
set search_path = public, pg_temp
as $$
declare v_driver uuid;
declare v_assignment uuid;
declare v_current public.stop_status;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_status not in ('arrived','delivered','failed') then raise exception 'invalid_stop_status'; end if;
  select s.assignment_id,s.status into v_assignment,v_current
    from public.assignment_stops s
    join public.assignments a on a.id=s.assignment_id
   where s.id=p_stop_id and a.driver_id=v_driver
     and a.status in ('accepted','in_progress')
   for update of s;
  if not found then raise exception 'active_stop_not_found'; end if;
  if p_status='arrived' and v_current <> 'pending' then raise exception 'stop_not_pending'; end if;
  if p_status in ('delivered','failed') and v_current <> 'arrived' then raise exception 'arrival_required'; end if;
  if p_status='failed' and nullif(trim(coalesce(p_reason,'')),'') is null then
    raise exception 'failure_reason_required';
  end if;
  update public.assignment_stops set
    status=p_status::public.stop_status,
    arrived_at=case when p_status='arrived' then now() else arrived_at end,
    delivered_at=case when p_status='delivered' then now() else delivered_at end,
    delivered_lat=case when p_status='delivered' then p_lat else delivered_lat end,
    delivered_lng=case when p_status='delivered' then p_lng else delivered_lng end,
    failure_reason=case when p_status='failed' then trim(p_reason) else failure_reason end,
    driver_note=coalesce(nullif(trim(coalesce(p_driver_note,'')),''),driver_note)
   where id=p_stop_id;
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,v_assignment,'stop_'||p_status,
    jsonb_build_object('stop_id',p_stop_id,'reason',nullif(trim(coalesce(p_reason,'')),'')),p_lat,p_lng);
end;
$$;

create or replace function public.driver_start_return(p_assignment_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_driver uuid;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if not exists(select 1 from public.assignments where id=p_assignment_id and driver_id=v_driver and status in ('accepted','in_progress')) then
    raise exception 'assignment_not_active';
  end if;
  if exists(select 1 from public.assignment_stops where assignment_id=p_assignment_id and status not in ('delivered','failed','skipped')) then
    raise exception 'stops_not_resolved';
  end if;
  update public.assignments set status='returning', returned_at=now()
   where id=p_assignment_id and driver_id=v_driver;
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type)
  values(auth.uid(),v_driver,p_assignment_id,'return_started');
end;
$$;

create or replace function public.driver_finish_assignment(p_assignment_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_driver uuid;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  update public.assignments set status='completed', completed_at=now()
   where id=p_assignment_id and driver_id=v_driver and status='returning';
  if not found then raise exception 'assignment_not_returning'; end if;
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type)
  values(auth.uid(),v_driver,p_assignment_id,'assignment_completed');
end;
$$;

revoke all on function public.driver_respond_assignment(uuid,boolean,text) from public;
revoke all on function public.driver_update_stop(uuid,text,text,text,double precision,double precision) from public;
revoke all on function public.driver_start_return(uuid) from public;
revoke all on function public.driver_finish_assignment(uuid) from public;
grant execute on function public.driver_respond_assignment(uuid,boolean,text) to authenticated;
grant execute on function public.driver_update_stop(uuid,text,text,text,double precision,double precision) to authenticated;
grant execute on function public.driver_start_return(uuid) to authenticated;
grant execute on function public.driver_finish_assignment(uuid) to authenticated;
