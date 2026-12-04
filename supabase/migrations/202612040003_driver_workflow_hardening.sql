-- Tighten driver workflow: ordered stops and GPS-confirmed return/shift completion.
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
declare v_order integer;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_status not in ('arrived','delivered','failed') then raise exception 'invalid_stop_status'; end if;
  select s.assignment_id,s.status,s.stop_order into v_assignment,v_current,v_order
    from public.assignment_stops s
    join public.assignments a on a.id=s.assignment_id
   where s.id=p_stop_id and a.driver_id=v_driver
     and a.status in ('accepted','in_progress')
   for update of s;
  if not found then raise exception 'active_stop_not_found'; end if;
  if exists(select 1 from public.assignment_stops prior
    where prior.assignment_id=v_assignment and prior.stop_order<v_order
      and prior.status not in ('delivered','failed','skipped')) then
    raise exception 'complete_previous_stop_first';
  end if;
  if p_status='arrived' and v_current <> 'pending' then raise exception 'stop_not_pending'; end if;
  if p_status in ('delivered','failed') and v_current <> 'arrived' then raise exception 'arrival_required'; end if;
  if p_status='failed' and nullif(trim(coalesce(p_reason,'')),'') is null then raise exception 'failure_reason_required'; end if;
  if p_status='delivered' and (p_lat is null or p_lng is null) then raise exception 'delivery_gps_required'; end if;
  update public.assignment_stops set
    status=p_status::public.stop_status,
    arrived_at=case when p_status='arrived' then now() else arrived_at end,
    delivered_at=case when p_status='delivered' then now() else delivered_at end,
    delivered_lat=case when p_status='delivered' then p_lat else delivered_lat end,
    delivered_lng=case when p_status='delivered' then p_lng else delivered_lng end,
    failure_reason=case when p_status='failed' then trim(p_reason) else failure_reason end,
    driver_note=coalesce(nullif(trim(coalesce(p_driver_note,'')),''),driver_note)
   where id=p_stop_id;
  update public.assignments set status='in_progress'
   where id=v_assignment and status='accepted';
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,v_assignment,'stop_'||p_status,
    jsonb_build_object('stop_id',p_stop_id,'reason',nullif(trim(coalesce(p_reason,'')),'')),p_lat,p_lng);
end;
$$;

create or replace function public.driver_finish_assignment(
  p_assignment_id uuid,
  p_lat double precision,
  p_lng double precision
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_driver uuid;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null then raise exception 'return_gps_required'; end if;
  if not exists(select 1 from public.assignments where id=p_assignment_id and driver_id=v_driver and status='returning') then
    raise exception 'assignment_not_returning';
  end if;
  update public.assignments set status='completed', completed_at=now()
   where id=p_assignment_id and driver_id=v_driver and status='returning';
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,p_assignment_id,'assignment_completed','{}'::jsonb,p_lat,p_lng);
end;
$$;

create or replace function public.driver_finish_shift(
  p_shift_id uuid,
  p_lat double precision,
  p_lng double precision
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_driver uuid;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null then raise exception 'checkout_gps_required'; end if;
  if exists(select 1 from public.assignments where shift_id=p_shift_id and driver_id=v_driver
      and status in ('offered','accepted','in_progress','returning')) then
    raise exception 'active_assignments_remain';
  end if;
  update public.shifts set status='ended',ended_at=now(),checkout_lat=p_lat,checkout_lng=p_lng
   where id=p_shift_id and driver_id=v_driver and status='active';
  if not found then raise exception 'active_shift_not_found'; end if;
  update public.drivers set operational_status='offline' where id=v_driver;
  insert into public.audit_events(actor_id,driver_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,'shift_ended',jsonb_build_object('shift_id',p_shift_id),p_lat,p_lng);
end;
$$;

revoke all on function public.driver_finish_assignment(uuid) from public, authenticated;
revoke all on function public.driver_finish_assignment(uuid,double precision,double precision) from public;
revoke all on function public.driver_finish_shift(uuid,double precision,double precision) from public;
grant execute on function public.driver_finish_assignment(uuid,double precision,double precision) to authenticated;
grant execute on function public.driver_finish_shift(uuid,double precision,double precision) to authenticated;
