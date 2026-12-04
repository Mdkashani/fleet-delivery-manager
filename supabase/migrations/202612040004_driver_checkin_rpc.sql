-- Make driver check-in a single audited server-side operation.
create or replace function public.driver_start_shift(p_lat double precision,p_lng double precision)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_driver uuid;
declare v_shift uuid;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null then raise exception 'checkin_gps_required'; end if;
  if exists(select 1 from public.shifts where driver_id=v_driver and status='active') then
    raise exception 'shift_already_active';
  end if;
  insert into public.shifts(driver_id,checkin_lat,checkin_lng,status)
  values(v_driver,p_lat,p_lng,'active') returning id into v_shift;
  update public.drivers set operational_status='present' where id=v_driver;
  insert into public.audit_events(actor_id,driver_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,'shift_started',jsonb_build_object('shift_id',v_shift),p_lat,p_lng);
  return v_shift;
end;
$$;
revoke all on function public.driver_start_shift(double precision,double precision) from public;
grant execute on function public.driver_start_shift(double precision,double precision) to authenticated;

-- Driver state transitions must go through the validated RPCs, not direct table updates.
drop policy if exists "driver update own assignment" on public.assignments;
drop policy if exists "driver update assigned stop" on public.assignment_stops;
drop policy if exists "shift own or manager update" on public.shifts;
create policy "manager shift writes" on public.shifts for update to authenticated
using((select public.is_manager())) with check((select public.is_manager()));
