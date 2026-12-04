-- Driver GPS delivery queue, idempotent ingestion, server geofence and vehicle binding.
alter table public.location_pings add column if not exists client_ping_id text;
create unique index if not exists location_pings_client_ping_id_uidx
  on public.location_pings(client_ping_id) where client_ping_id is not null;

create table if not exists public.store_geofence (
  id boolean primary key default true check(id),
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  radius_m integer not null default 180 check(radius_m between 30 and 2000),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id)
);
alter table public.store_geofence enable row level security;
drop policy if exists "manager geofence read" on public.store_geofence;
drop policy if exists "manager geofence write" on public.store_geofence;
create policy "manager geofence read" on public.store_geofence for select to authenticated using((select public.is_manager()));
create policy "manager geofence write" on public.store_geofence for all to authenticated using((select public.is_manager())) with check((select public.is_manager()));
grant select,insert,update,delete on public.store_geofence to authenticated;

create or replace function public.driver_start_shift(
  p_lat double precision,p_lng double precision,p_vehicle_id uuid default null
) returns uuid
language plpgsql security definer set search_path=public,pg_temp
as $$
declare v_driver uuid; declare v_shift uuid; declare v_lat double precision;
declare v_lng double precision; declare v_radius integer; declare v_distance double precision;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'checkin_gps_required'; end if;
  select latitude,longitude,radius_m into v_lat,v_lng,v_radius from public.store_geofence where id=true;
  if not found then raise exception 'store_geofence_not_configured'; end if;
  v_distance:=6371000*2*asin(sqrt(
    power(sin(radians(p_lat-v_lat)/2),2)+cos(radians(v_lat))*cos(radians(p_lat))*power(sin(radians(p_lng-v_lng)/2),2)
  ));
  if v_distance>v_radius then raise exception 'outside_store_geofence'; end if;
  if p_vehicle_id is not null and not exists(select 1 from public.vehicles where id=p_vehicle_id and driver_id=v_driver and is_active) then
    raise exception 'vehicle_not_assigned_to_driver';
  end if;
  if exists(select 1 from public.shifts where driver_id=v_driver and status='active') then raise exception 'shift_already_active'; end if;
  insert into public.shifts(driver_id,vehicle_id,checkin_lat,checkin_lng,status)
  values(v_driver,p_vehicle_id,p_lat,p_lng,'active') returning id into v_shift;
  update public.drivers set operational_status='present' where id=v_driver;
  insert into public.audit_events(actor_id,driver_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,'shift_started',jsonb_build_object('shift_id',v_shift,'vehicle_id',p_vehicle_id,'distance_to_store_m',round(v_distance)),p_lat,p_lng);
  return v_shift;
end $$;
revoke all on function public.driver_start_shift(double precision,double precision) from public,authenticated;
revoke all on function public.driver_start_shift(double precision,double precision,uuid) from public;
grant execute on function public.driver_start_shift(double precision,double precision,uuid) to authenticated;

create or replace function public.driver_ingest_location_ping(
  p_client_ping_id text,p_shift_id uuid,p_lat double precision,p_lng double precision,
  p_accuracy_m double precision,p_recorded_at timestamptz
) returns uuid
language plpgsql security definer set search_path=public,pg_temp
as $$
declare v_driver uuid; declare v_id uuid;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if nullif(trim(p_client_ping_id),'') is null then raise exception 'ping_id_required'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'invalid_coordinates'; end if;
  if not exists(select 1 from public.shifts where id=p_shift_id and driver_id=v_driver and status='active') then raise exception 'active_shift_not_found'; end if;
  insert into public.location_pings(client_ping_id,driver_id,shift_id,lat,lng,accuracy_m,recorded_at)
  values(p_client_ping_id,v_driver,p_shift_id,p_lat,p_lng,p_accuracy_m,coalesce(p_recorded_at,now()))
  on conflict(client_ping_id) where client_ping_id is not null do nothing
  returning id into v_id;
  if v_id is null then select id into v_id from public.location_pings where client_ping_id=p_client_ping_id and driver_id=v_driver; end if;
  if v_id is null then raise exception 'ping_id_conflict'; end if;
  return v_id;
end $$;
revoke all on function public.driver_ingest_location_ping(text,uuid,double precision,double precision,double precision,timestamptz) from public;
grant execute on function public.driver_ingest_location_ping(text,uuid,double precision,double precision,double precision,timestamptz) to authenticated;

-- Ensure INSERT events can be consumed by authenticated driver clients.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname='supabase_realtime' and schemaname='public' and tablename='assignments'
  ) then
    alter publication supabase_realtime add table public.assignments;
  end if;
end $$;
