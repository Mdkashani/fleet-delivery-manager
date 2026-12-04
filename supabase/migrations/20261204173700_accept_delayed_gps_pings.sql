-- Permit offline GPS queue uploads after shift end, but only for the owning driver's real shift window.
create or replace function private.driver_ingest_location_ping(
  p_client_ping_id text,
  p_shift_id uuid,
  p_lat double precision,
  p_lng double precision,
  p_accuracy_m double precision,
  p_recorded_at timestamptz
)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare
  v_driver uuid;
  v_id uuid;
  v_recorded_at timestamptz;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if nullif(trim(p_client_ping_id),'') is null then raise exception 'ping_id_required'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'invalid_coordinates';
  end if;

  v_recorded_at:=coalesce(p_recorded_at,now());
  if v_recorded_at>now()+interval '1 minute' or v_recorded_at<now()-interval '30 days' then
    raise exception 'invalid_recorded_at';
  end if;

  if not exists(
    select 1 from public.shifts s
    where s.id=p_shift_id
      and s.driver_id=v_driver
      and v_recorded_at>=s.started_at-interval '1 minute'
      and (s.ended_at is null or v_recorded_at<=s.ended_at+interval '5 minutes')
  ) then
    raise exception 'shift_not_owned_or_ping_outside_shift_window';
  end if;

  insert into public.location_pings(client_ping_id,driver_id,shift_id,lat,lng,accuracy_m,recorded_at)
  values(p_client_ping_id,v_driver,p_shift_id,p_lat,p_lng,p_accuracy_m,v_recorded_at)
  on conflict(client_ping_id) where client_ping_id is not null do nothing
  returning id into v_id;

  if v_id is null then
    select id into v_id from public.location_pings
    where client_ping_id=p_client_ping_id and driver_id=v_driver and shift_id=p_shift_id;
  end if;
  if v_id is null then raise exception 'ping_id_conflict'; end if;
  return v_id;
end;
$$;
revoke all on function private.driver_ingest_location_ping(text,uuid,double precision,double precision,double precision,timestamptz) from public,anon;
grant execute on function private.driver_ingest_location_ping(text,uuid,double precision,double precision,double precision,timestamptz) to authenticated,service_role;
