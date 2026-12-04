-- Reconcile the original multi-branch geofence schema with branch ownership and approval workflow.
-- Pin helper-function search paths; both helpers remain invoker-scoped.
create or replace function public.is_manager()
returns boolean language sql stable security invoker
set search_path=public,pg_temp
as $$
 select coalesce((auth.jwt()->'app_metadata'->>'role')='manager',false);
$$;

create or replace function public.current_driver_id()
returns uuid language sql stable security invoker
set search_path=public,pg_temp
as $$
 select id from public.drivers
 where user_id=(select auth.uid()) and is_active=true
 limit 1;
$$;


-- This migration intentionally fails closed: missing branch coordinates or manager membership
-- prevent check-in/approval rather than silently selecting another branch.

alter table public.branches
  add column if not exists code text,
  add column if not exists phone text not null default '1899',
  add column if not exists maps_url text;

-- Branch two may be registered before its exact GPS pin is configured.
alter table public.branches alter column latitude drop not null;
alter table public.branches alter column longitude drop not null;

update public.branches
set code = case when name = 'شعبه اول' then 'branch_1'
                when name = 'شعبه دوم' then 'branch_2'
                else code end
where code is null;

create unique index if not exists branches_code_uidx on public.branches(code);

insert into public.branches(code,name,phone,maps_url,is_active)
values
 ('branch_1','شعبه اول','1899','https://maps.app.goo.gl/wpAxiBr3NA1zk2yx7?g_st=ac',true),
 ('branch_2','شعبه دوم','1899','https://maps.app.goo.gl/GMxdCGYjzLxBFGSJ8?g_st=ac',true)
on conflict(code) do update
set name=excluded.name,phone=excluded.phone,maps_url=excluded.maps_url,is_active=true;

alter table public.branches add constraint branches_coordinates_pair_check
  check ((latitude is null) = (longitude is null));

-- Each courier has exactly one primary branch. Cross-branch work never changes this ownership.
alter table public.drivers add column if not exists home_branch_id uuid references public.branches(id);
create index if not exists drivers_home_branch_status_queue_idx
  on public.drivers(home_branch_id,operational_status,dispatch_rank,last_dispatch_at)
  where is_active=true;

-- A branch manager is explicitly assigned to a branch. No global-manager fallback is allowed
-- for approval of support requests.
create table if not exists public.branch_manager_members (
  branch_id uuid not null references public.branches(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  is_active boolean not null default true,
  assigned_at timestamptz not null default now(),
  assigned_by uuid references auth.users(id),
  primary key(branch_id,user_id)
);
alter table public.branch_manager_members enable row level security;
drop policy if exists branch_manager_members_manager_read on public.branch_manager_members;
drop policy if exists branch_manager_members_manager_write on public.branch_manager_members;
create policy branch_manager_members_manager_read on public.branch_manager_members
  for select to authenticated using ((select public.is_manager()));
create policy branch_manager_members_manager_write on public.branch_manager_members
  for all to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
grant select,insert,update,delete on public.branch_manager_members to authenticated;

create or replace function public.is_branch_manager(p_branch_id uuid)
returns boolean language sql stable security definer
set search_path=public,pg_temp
as $$
  select exists(
    select 1 from public.branch_manager_members m
    where m.branch_id=p_branch_id and m.user_id=auth.uid() and m.is_active
  );
$$;
revoke all on function public.is_branch_manager(uuid) from public;
grant execute on function public.is_branch_manager(uuid) to authenticated;

-- Drivers can read active branch metadata to display their own branch; managers can read all.
drop policy if exists "branches manager read" on public.branches;
drop policy if exists "active branches visible to drivers" on public.branches;
drop policy if exists "branches manager write" on public.branches;
drop policy if exists "manager branches write" on public.branches;
create policy branches_visible_to_authenticated_drivers on public.branches
  for select to authenticated using (
    is_active and (
      (select public.is_manager()) or
      exists(select 1 from public.drivers d where d.home_branch_id=branches.id and d.user_id=auth.uid())
    )
  );
create policy branches_manager_write on public.branches
  for all to authenticated using ((select public.is_manager()))
  with check ((select public.is_manager()));
grant select,insert,update,delete on public.branches to authenticated;

-- Driver check-in is bound to the courier's home branch, not a branch selected by the courier.
create or replace function public.driver_start_shift(
  p_lat double precision,p_lng double precision,p_vehicle_id uuid,p_branch_id uuid
) returns uuid
language plpgsql security definer set search_path=public,pg_temp
as $$
declare v_driver uuid; declare v_shift uuid; declare v_lat double precision;
declare v_lng double precision; declare v_radius integer; declare v_home_branch uuid;
declare v_distance double precision;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'checkin_gps_required';
  end if;
  select home_branch_id into v_home_branch from public.drivers where id=v_driver and is_active;
  if v_home_branch is null then raise exception 'driver_home_branch_not_configured'; end if;
  if p_branch_id is distinct from v_home_branch then raise exception 'checkin_only_at_home_branch'; end if;
  select latitude,longitude,radius_m into v_lat,v_lng,v_radius
  from public.branches where id=v_home_branch and is_active=true;
  if not found or v_lat is null or v_lng is null then raise exception 'home_branch_geofence_not_configured'; end if;
  v_distance:=6371000*2*asin(sqrt(
    power(sin(radians(p_lat-v_lat)/2),2)+cos(radians(v_lat))*cos(radians(p_lat))*power(sin(radians(p_lng-v_lng)/2),2)
  ));
  if v_distance>v_radius then raise exception 'outside_home_branch_geofence'; end if;
  if p_vehicle_id is not null and not exists(
    select 1 from public.vehicles where id=p_vehicle_id and driver_id=v_driver and is_active
  ) then raise exception 'vehicle_not_assigned_to_driver'; end if;
  if exists(select 1 from public.shifts where driver_id=v_driver and status='active') then
    raise exception 'shift_already_active';
  end if;
  insert into public.shifts(driver_id,vehicle_id,branch_id,checkin_lat,checkin_lng,status)
  values(v_driver,p_vehicle_id,v_home_branch,p_lat,p_lng,'active') returning id into v_shift;
  update public.drivers set operational_status='present' where id=v_driver;
  insert into public.audit_events(actor_id,driver_id,event_type,event_data,lat,lng)
  values(auth.uid(),v_driver,'shift_started',
    jsonb_build_object('shift_id',v_shift,'vehicle_id',p_vehicle_id,'home_branch_id',v_home_branch),
    p_lat,p_lng);
  return v_shift;
end $$;
revoke all on function public.driver_start_shift(double precision,double precision,uuid,uuid) from public;
grant execute on function public.driver_start_shift(double precision,double precision,uuid,uuid) to authenticated;

-- Never rank an unconfigured branch ahead of branches with verified coordinates.
create or replace function public.manager_resolve_order_branch(p_order_id uuid)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare v_customer_lat double precision; declare v_customer_lng double precision; declare v_branch uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select c.lat,c.lng into v_customer_lat,v_customer_lng
 from public.orders o join public.customers c on c.id=o.customer_id where o.id=p_order_id;
 if v_customer_lat is null or v_customer_lng is null then raise exception 'customer_coordinates_required'; end if;
 select b.id into v_branch from public.branches b
 where b.is_active and b.latitude is not null and b.longitude is not null
 order by (2*6371000*asin(sqrt(
   power(sin(radians(b.latitude-v_customer_lat)/2),2)+
   cos(radians(v_customer_lat))*cos(radians(b.latitude))*power(sin(radians(b.longitude-v_customer_lng)/2),2)
 ))) asc limit 1;
 if v_branch is null then raise exception 'branch_coordinates_not_configured'; end if;
 update public.orders set serving_branch_id=v_branch where id=p_order_id;
 return v_branch;
end $$;
revoke all on function public.manager_resolve_order_branch(uuid) from public;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated;

-- Normal dispatch candidate lists contain only the order's serving-branch couriers.
-- Remote couriers can enter a dispatch only through the separately approved invitation flow.
create or replace function public.manager_dispatch_candidates(p_order_id uuid)
returns table(
 driver_id uuid, driver_name text, phone text, home_branch_id uuid,
 branch_name text, is_home_branch boolean, dispatch_rank integer,
 last_dispatch_at timestamptz, operational_status text
)
language plpgsql security definer set search_path=public,pg_temp
as $$
declare v_branch uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select o.serving_branch_id into v_branch from public.orders o where o.id=p_order_id;
 if v_branch is null then v_branch:=public.manager_resolve_order_branch(p_order_id); end if;
 return query
 select d.id,d.full_name,d.phone,d.home_branch_id,b.name,
   true,d.dispatch_rank,d.last_dispatch_at,d.operational_status::text
 from public.drivers d
 join public.branches b on b.id=d.home_branch_id
 where d.home_branch_id=v_branch and d.is_active
   and d.operational_status in ('present','available')
   and exists(select 1 from public.shifts s where s.driver_id=d.id and s.status='active' and s.branch_id=v_branch)
 order by d.dispatch_rank asc,d.last_dispatch_at asc nulls first,d.full_name asc;
end $$;
revoke all on function public.manager_dispatch_candidates(uuid) from public;
grant execute on function public.manager_dispatch_candidates(uuid) to authenticated;

-- A support request must originate from the requesting operator's own managed branch.
create or replace function public.manager_request_branch_support(
 p_order_id uuid,p_target_branch_id uuid,p_driver_count integer default 1,
 p_cargo_description text default null,p_vehicle_type text default null
) returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare v_source uuid; declare v_id uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 if p_driver_count < 1 or p_driver_count > 20 then raise exception 'invalid_driver_count'; end if;
 select serving_branch_id into v_source from public.orders where id=p_order_id;
 if v_source is null then v_source:=public.manager_resolve_order_branch(p_order_id); end if;
 if not public.is_branch_manager(v_source) then raise exception 'source_branch_manager_required'; end if;
 if v_source=p_target_branch_id then raise exception 'support_branch_must_differ'; end if;
 if not exists(select 1 from public.branches where id=p_target_branch_id and is_active) then
   raise exception 'target_branch_inactive';
 end if;
 insert into public.branch_support_requests(
   requesting_manager_id,source_branch_id,target_branch_id,order_id,requested_driver_count,
   cargo_description,vehicle_type
 ) values(auth.uid(),v_source,p_target_branch_id,p_order_id,p_driver_count,p_cargo_description,p_vehicle_type)
 returning id into v_id;
 return v_id;
end $$;
revoke all on function public.manager_request_branch_support(uuid,uuid,integer,text,text) from public;
grant execute on function public.manager_request_branch_support(uuid,uuid,integer,text,text) to authenticated;

-- Approval is exclusively performed by an active manager assigned to the target branch.
create or replace function public.manager_review_branch_support(
 p_request_id uuid,p_approve boolean,p_note text default null
) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare v_target uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select target_branch_id into v_target from public.branch_support_requests
 where id=p_request_id and status='pending' for update;
 if not found then raise exception 'request_not_pending'; end if;
 if not public.is_branch_manager(v_target) then raise exception 'target_branch_manager_required'; end if;
 update public.branch_support_requests set
   status=case when p_approve then 'approved' else 'rejected' end,
   reviewed_by=auth.uid(),reviewed_at=now(),review_note=nullif(trim(p_note),'')
 where id=p_request_id;
end $$;
revoke all on function public.manager_review_branch_support(uuid,boolean,text) from public;
grant execute on function public.manager_review_branch_support(uuid,boolean,text) to authenticated;

-- Only the source branch manager can invite. Invited couriers must be active on shift
-- at their home branch and must explicitly accept. No automatic assignment occurs.
create or replace function public.manager_invite_support_drivers(p_request_id uuid,p_driver_ids uuid[])
returns integer language plpgsql security definer set search_path=public,pg_temp as $$
declare v_req public.branch_support_requests%rowtype; declare v_id uuid; declare v_count integer:=0; declare v_existing integer:=0;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select * into v_req from public.branch_support_requests where id=p_request_id for update;
 if not found or v_req.status<>'approved' then raise exception 'support_not_approved'; end if;
 if not public.is_branch_manager(v_req.source_branch_id) then raise exception 'source_branch_manager_required'; end if;
 if coalesce(array_length(p_driver_ids,1),0)=0 then raise exception 'drivers_required'; end if;
 select count(*)::integer into v_existing from public.branch_support_request_drivers where request_id=p_request_id and status in ('invited','accepted','assigned');
 if v_existing+array_length(p_driver_ids,1)>v_req.requested_driver_count then raise exception 'too_many_drivers'; end if;
 foreach v_id in array p_driver_ids loop
  if not exists(
    select 1 from public.drivers d join public.shifts s on s.driver_id=d.id
    where d.id=v_id and d.home_branch_id=v_req.target_branch_id and d.is_active
      and d.operational_status in ('present','available')
      and s.status='active' and s.branch_id=v_req.target_branch_id
  ) then raise exception 'driver_not_available_in_target_home_branch'; end if;
  insert into public.branch_support_request_drivers(request_id,driver_id)
  values(p_request_id,v_id) on conflict(request_id,driver_id) do nothing;
  v_count:=v_count+1;
 end loop;
 return v_count;
end $$;
revoke all on function public.manager_invite_support_drivers(uuid,uuid[]) from public;
grant execute on function public.manager_invite_support_drivers(uuid,uuid[]) to authenticated;

-- Driver response remains separate from assignment and cannot change home_branch_id.
create or replace function public.driver_respond_branch_support(p_invitation_id uuid,p_accept boolean)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare v_driver uuid;
begin
 v_driver:=public.current_driver_id();
 if v_driver is null then raise exception 'driver_profile_not_found'; end if;
 update public.branch_support_request_drivers s
 set status=case when p_accept then 'accepted' else 'declined' end,responded_at=now()
 from public.drivers d
 where s.id=p_invitation_id and s.driver_id=d.id and d.id=v_driver
   and s.status='invited'
   and exists(select 1 from public.branch_support_requests r
     where r.id=s.request_id and r.status='approved' and r.target_branch_id=d.home_branch_id)
   and d.is_active and d.operational_status in ('present','available')
   and exists(select 1 from public.shifts sh where sh.driver_id=d.id and sh.status='active' and sh.branch_id=d.home_branch_id);
 if not found then raise exception 'invitation_not_found_or_not_yours'; end if;
end $$;
revoke all on function public.driver_respond_branch_support(uuid,boolean) from public;
grant execute on function public.driver_respond_branch_support(uuid,boolean) to authenticated;

-- Allow an invited courier to read the parent request details without exposing other requests.
create or replace function public.driver_has_support_invitation(p_request_id uuid)
returns boolean language sql stable security definer
set search_path=public,pg_temp
as $$
 select exists(
   select 1 from public.branch_support_request_drivers s
   join public.drivers d on d.id=s.driver_id
   where s.request_id=p_request_id and d.user_id=auth.uid()
 );
$$;
revoke all on function public.driver_has_support_invitation(uuid) from public;
grant execute on function public.driver_has_support_invitation(uuid) to authenticated;

-- Restrict request visibility to the two branches involved.
drop policy if exists branch_support_manager_access on public.branch_support_requests;
drop policy if exists branch_support_driver_request_read on public.branch_support_requests;
create policy branch_support_driver_request_read on public.branch_support_requests
 for select to authenticated using (public.driver_has_support_invitation(id));
create policy branch_support_manager_access on public.branch_support_requests
 for select to authenticated using (
   (select public.is_manager()) and (
     public.is_branch_manager(source_branch_id) or public.is_branch_manager(target_branch_id)
   )
 );
drop policy if exists branch_support_driver_read on public.branch_support_request_drivers;
create policy branch_support_driver_read on public.branch_support_request_drivers
 for select to authenticated using (
   exists(select 1 from public.drivers d where d.id=driver_id and d.user_id=auth.uid())
   or exists(select 1 from public.branch_support_requests r
     where r.id=request_id and (public.is_branch_manager(r.source_branch_id) or public.is_branch_manager(r.target_branch_id)))
 );

-- Enforce branch ownership at the database boundary, not only in the web form.
create or replace function public.validate_assignment_home_branch()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_home uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select home_branch_id into v_home from public.drivers where id=new.driver_id and is_active;
 if v_home is null then raise exception 'driver_home_branch_not_configured'; end if;
 if new.dispatch_branch_id is null then raise exception 'dispatch_branch_required'; end if;
 if new.shift_id is null or not exists(
   select 1 from public.shifts s
   where s.id=new.shift_id and s.driver_id=new.driver_id and s.status='active' and s.branch_id=v_home
 ) then raise exception 'driver_active_home_branch_shift_required'; end if;
 if v_home<>new.dispatch_branch_id and not exists(
   select 1 from public.branch_support_request_drivers i
   join public.branch_support_requests r on r.id=i.request_id
   where i.driver_id=new.driver_id and i.status='accepted'
     and r.status='approved' and r.source_branch_id=new.dispatch_branch_id
     and r.target_branch_id=v_home
 ) then raise exception 'accepted_cross_branch_support_invitation_required'; end if;
 return new;
end $$;
revoke all on function public.validate_assignment_home_branch() from public;
create trigger assignments_validate_home_branch_insert
before insert on public.assignments
for each row execute function public.validate_assignment_home_branch();
create trigger assignments_validate_home_branch_update
before update of driver_id,shift_id,dispatch_branch_id on public.assignments
for each row execute function public.validate_assignment_home_branch();

create or replace function public.validate_assignment_stop_branch()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_dispatch uuid; declare v_home uuid; declare v_serving uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select a.dispatch_branch_id,d.home_branch_id,o.serving_branch_id
 into v_dispatch,v_home,v_serving
 from public.assignments a
 join public.drivers d on d.id=a.driver_id
 join public.orders o on o.id=new.order_id
 where a.id=new.assignment_id;
 if not found then raise exception 'assignment_order_or_driver_not_found'; end if;
 if v_dispatch is null or v_serving is distinct from v_dispatch then
   raise exception 'order_and_assignment_branch_must_match';
 end if;
 if v_home<>v_dispatch and not exists(
   select 1 from public.branch_support_request_drivers i
   join public.branch_support_requests r on r.id=i.request_id
   where i.driver_id=(select driver_id from public.assignments where id=new.assignment_id)
     and i.status='accepted' and r.status='approved'
     and r.source_branch_id=v_dispatch and r.target_branch_id=v_home
     and r.order_id=new.order_id
 ) then raise exception 'support_invitation_must_match_exact_order'; end if;
 return new;
end $$;
revoke all on function public.validate_assignment_stop_branch() from public;
create trigger assignment_stops_validate_branch_insert
before insert on public.assignment_stops
for each row execute function public.validate_assignment_stop_branch();
create trigger assignment_stops_validate_branch_update
before update of assignment_id,order_id on public.assignment_stops
for each row execute function public.validate_assignment_stop_branch();

create or replace function public.mark_support_invitation_assigned_from_stop()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_home uuid; declare v_dispatch uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select d.home_branch_id,a.dispatch_branch_id into v_home,v_dispatch
 from public.assignments a join public.drivers d on d.id=a.driver_id
 where a.id=new.assignment_id;
 if v_home is distinct from v_dispatch then
   update public.branch_support_request_drivers i
   set status='assigned',responded_at=coalesce(responded_at,now())
   from public.branch_support_requests r
   where i.request_id=r.id and i.driver_id=(select driver_id from public.assignments where id=new.assignment_id)
     and i.status='accepted' and r.status='approved'
     and r.source_branch_id=v_dispatch and r.target_branch_id=v_home and r.order_id=new.order_id;
   if not found then raise exception 'accepted_support_invitation_not_found_for_assignment'; end if;
 end if;
 return new;
end $$;
revoke all on function public.mark_support_invitation_assigned_from_stop() from public;
create trigger assignment_stops_mark_support_assigned
after insert on public.assignment_stops
for each row execute function public.mark_support_invitation_assigned_from_stop();

-- Record the final manual dispatch of an accepted support invitation.
create or replace function public.manager_mark_support_driver_assigned(
 p_invitation_id uuid,p_assignment_id uuid
) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare v_request public.branch_support_requests%rowtype; declare v_driver uuid;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select r into v_request
 from public.branch_support_requests r
 join public.branch_support_request_drivers s on s.request_id=r.id
 where s.id=p_invitation_id and s.status in ('accepted','assigned') for update of s;
 if not found then raise exception 'accepted_support_invitation_required'; end if;
 select driver_id into v_driver from public.branch_support_request_drivers
 where id=p_invitation_id and status in ('accepted','assigned');
 if not public.is_branch_manager(v_request.source_branch_id) then raise exception 'source_branch_manager_required'; end if;
 if not exists(
   select 1 from public.assignments a
   join public.assignment_stops st on st.assignment_id=a.id
   where a.id=p_assignment_id and a.driver_id=v_driver
     and a.dispatch_branch_id=v_request.source_branch_id and st.order_id=v_request.order_id
 ) then raise exception 'assignment_does_not_match_support_request'; end if;
 update public.branch_support_request_drivers set status='assigned'
 where id=p_invitation_id and status in ('accepted','assigned');
end $$;
revoke all on function public.manager_mark_support_driver_assigned(uuid,uuid) from public;
grant execute on function public.manager_mark_support_driver_assigned(uuid,uuid) to authenticated;

do $$
begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
   and schemaname='public' and tablename='branch_support_request_drivers') then
   alter publication supabase_realtime add table public.branch_support_request_drivers;
 end if;
end $$;
