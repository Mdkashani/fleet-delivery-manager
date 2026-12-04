-- Multi-branch support: each branch owns an independent geofence and shifts record their branch.
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  address text,
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  radius_m integer not null default 180 check(radius_m between 30 and 2000),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id)
);
alter table public.branches enable row level security;
drop policy if exists "manager branches read" on public.branches;
drop policy if exists "manager branches write" on public.branches;
create policy "active branches visible to drivers" on public.branches for select to authenticated using(is_active and ((select public.is_manager()) or (select public.current_driver_id()) is not null));
create policy "manager branches write" on public.branches for all to authenticated using((select public.is_manager())) with check((select public.is_manager()));
grant select,insert,update,delete on public.branches to authenticated;

-- Preserve the existing single-store geofence as the first branch when present.
do $$
declare v_branch uuid;
begin
  if exists(select 1 from public.store_geofence) then
    insert into public.branches(name,address,latitude,longitude,radius_m)
    select 'شعبه اول','',latitude,longitude,radius_m from public.store_geofence
    on conflict(name) do nothing;
  end if;
end $$;

-- Remove the old singleton constraint and convert the geofence table to branch-keyed storage.
alter table public.store_geofence drop constraint if exists store_geofence_pkey;
alter table public.store_geofence drop constraint if exists store_geofence_id_check;
alter table public.store_geofence add column if not exists branch_id uuid;
do $$
declare v_branch uuid;
begin
  select id into v_branch from public.branches where name='شعبه اول' limit 1;
  update public.store_geofence set branch_id=v_branch where branch_id is null;
end $$;
alter table public.store_geofence alter column branch_id set not null;
alter table public.store_geofence add constraint store_geofence_branch_id_fkey foreign key(branch_id) references public.branches(id) on delete cascade;
create unique index if not exists store_geofence_branch_id_uidx on public.store_geofence(branch_id);
alter table public.store_geofence drop column if exists id;

-- Ensure the geofence rows and branch registry remain consistent.
insert into public.store_geofence(branch_id,latitude,longitude,radius_m,updated_at,updated_by)
select b.id,b.latitude,b.longitude,b.radius_m,b.updated_at,b.updated_by
from public.branches b
where not exists(select 1 from public.store_geofence g where g.branch_id=b.id)
on conflict(branch_id) do nothing;

alter table public.shifts add column if not exists branch_id uuid references public.branches(id);
create index if not exists shifts_branch_id_started_at_idx on public.shifts(branch_id,started_at desc);

-- Drop legacy signatures to prevent bypassing the required branch argument.
drop function if exists public.driver_start_shift(double precision,double precision,uuid);
drop function if exists public.driver_start_shift(double precision,double precision);

create or replace function public.driver_start_shift(
  p_lat double precision,p_lng double precision,p_vehicle_id uuid,p_branch_id uuid
) returns uuid
language plpgsql security definer set search_path=public,pg_temp
as $$
declare v_driver uuid; declare v_shift uuid; declare v_lat double precision;
declare v_lng double precision; declare v_radius integer; declare v_distance double precision;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'checkin_gps_required'; end if;
  if p_branch_id is null then raise exception 'branch_required'; end if;
  select latitude,longitude,radius_m into v_lat,v_lng,v_radius
  from public.branches where id=p_branch_id and is_active=true;
  if not found then raise exception 'branch_geofence_not_configured'; end if;
  if not exists(select 1 from public.branches where id=p_branch_id and is_active) then raise exception 'branch_inactive'; end if;
  v_distance:=6371000*2*asin(sqrt(
    power(sin(radians(p_lat-v_lat)/2),2)+cos(radians(v_lat))*cos(radians(p_lat))*power(sin(radians(p_lng-v_lng)/2),2)
  ));
  if v_distance>v_radius then raise exception 'outside_selected_branch_geofence'; end if;
  if p_vehicle_id is not null and not exists(select 1 from public.vehicles where id=p_vehicle_id and driver_id=v_driver and is_active) then
    raise exception 'vehicle_not_assigned_to_driver';
  end if;
  if exists(select 1 from public.shifts where driver_id=v_driver and status='active') then raise exception 'shift_already_active'; end if;
  insert into public.shifts(driver_id,vehicle_id,branch_id,checkin_lat,checkin_lng,status)
  values(v_driver,p_vehicle_id,p_branch_id,p_lat,p_lng,'active') returning id into v_shift;
  update public.drivers set operational_status='present' where id=v_driver;
  insert into public.audit_events(actor_id,driver_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,'shift_started',jsonb_build_object('shift_id',v_shift,'vehicle_id',p_vehicle_id,'branch_id',p_branch_id,'distance_to_branch_m',round(v_distance)),p_lat,p_lng);
  return v_shift;
end $$;
revoke all on function public.driver_start_shift(double precision,double precision,uuid,uuid) from public;
grant execute on function public.driver_start_shift(double precision,double precision,uuid,uuid) to authenticated;
