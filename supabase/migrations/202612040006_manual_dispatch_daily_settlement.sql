-- Manual dispatch queue, per-assignment vehicle/cargo, and immutable daily closeout.
alter table public.drivers
  add column if not exists dispatch_rank integer not null default 100 check(dispatch_rank > 0),
  add column if not exists last_dispatch_at timestamptz;

alter table public.assignments
  add column if not exists cargo_weight_kg numeric(8,2) check(cargo_weight_kg is null or cargo_weight_kg >= 0),
  add column if not exists cargo_volume_l numeric(10,2) check(cargo_volume_l is null or cargo_volume_l >= 0),
  add column if not exists cargo_notes text,
  add column if not exists vehicle_change_requested boolean not null default false,
  add column if not exists vehicle_change_note text;

create index if not exists drivers_dispatch_queue_idx
  on public.drivers(is_active, operational_status, dispatch_rank, last_dispatch_at);

create table if not exists public.daily_settlements (
  id uuid primary key default gen_random_uuid(),
  settlement_date date not null,
  driver_id uuid not null references public.drivers(id),
  assignment_count integer not null default 0,
  stop_count integer not null default 0,
  package_count integer not null default 0,
  fare_total_toman bigint not null default 0,
  tip_total_toman bigint not null default 0,
  total_toman bigint generated always as (fare_total_toman + tip_total_toman) stored,
  manager_id uuid not null references auth.users(id),
  settled_at timestamptz not null default now(),
  unique(settlement_date, driver_id)
);

create table if not exists public.daily_settlement_items (
  id uuid primary key default gen_random_uuid(),
  settlement_id uuid not null references public.daily_settlements(id) on delete restrict,
  assignment_id uuid not null references public.assignments(id),
  customer_names text not null default '',
  package_count integer not null default 0,
  fare_toman bigint not null default 0,
  tip_toman bigint not null default 0,
  vehicle_type text,
  unique(settlement_id, assignment_id)
);

alter table public.daily_settlements enable row level security;
alter table public.daily_settlement_items enable row level security;
drop policy if exists "manager daily settlement read" on public.daily_settlements;
drop policy if exists "manager daily settlement items read" on public.daily_settlement_items;
drop policy if exists "manager daily settlement write" on public.daily_settlements;
drop policy if exists "manager daily settlement items write" on public.daily_settlement_items;
create policy "manager daily settlement read" on public.daily_settlements for select to authenticated using((select public.is_manager()));
create policy "manager daily settlement items read" on public.daily_settlement_items for select to authenticated using((select public.is_manager()));
create policy "manager daily settlement write" on public.daily_settlements for all to authenticated using((select public.is_manager())) with check((select public.is_manager()));
create policy "manager daily settlement items write" on public.daily_settlement_items for all to authenticated using((select public.is_manager())) with check((select public.is_manager()));
grant select,insert,update,delete on public.daily_settlements, public.daily_settlement_items to authenticated;

create or replace function public.manager_closeout_day(p_date date default current_date)
returns integer
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_manager uuid; declare v_count integer;
begin
  if not public.is_manager() then raise exception 'manager_only'; end if;
  v_manager := auth.uid();

  insert into public.daily_settlements(
    settlement_date,driver_id,assignment_count,stop_count,package_count,
    fare_total_toman,tip_total_toman,manager_id
  )
  select p_date,x.driver_id,x.assignment_count,x.stop_count,x.package_count,
    x.fare_total_toman,x.tip_total_toman,v_manager
  from (
    select a.driver_id,
      count(a.id)::integer as assignment_count,
      coalesce((select count(*) from public.assignment_stops s join public.assignments ax on ax.id=s.assignment_id where ax.driver_id=a.driver_id and ax.status='completed' and ax.completed_at>=p_date::timestamptz and ax.completed_at<(p_date+1)::timestamptz),0)::integer as stop_count,
      coalesce((select sum(o.package_count) from public.assignment_stops s join public.assignments ax on ax.id=s.assignment_id join public.orders o on o.id=s.order_id where ax.driver_id=a.driver_id and ax.status='completed' and ax.completed_at>=p_date::timestamptz and ax.completed_at<(p_date+1)::timestamptz),0)::integer as package_count,
      coalesce(sum(coalesce(e.final_amount_toman,0)),0)::bigint as fare_total_toman,
      coalesce(sum(coalesce(e.tip_toman,0)),0)::bigint as tip_total_toman
    from public.assignments a
    left join public.route_earnings e on e.assignment_id=a.id
    where a.status='completed' and a.completed_at>=p_date::timestamptz and a.completed_at<(p_date+1)::timestamptz
    group by a.driver_id
  ) x
  on conflict(settlement_date,driver_id) do nothing;

  insert into public.daily_settlement_items(
    settlement_id,assignment_id,customer_names,package_count,fare_toman,tip_toman,vehicle_type
  )
  select ds.id,a.id,coalesce(x.customer_names,''),coalesce(x.package_count,0)::integer,
    coalesce(e.final_amount_toman,0),coalesce(e.tip_toman,0),v.vehicle_type
  from public.daily_settlements ds
  join public.assignments a on a.driver_id=ds.driver_id
    and a.status='completed'
    and a.completed_at >= ds.settlement_date::timestamptz
    and a.completed_at < (ds.settlement_date + 1)::timestamptz
  left join lateral (
    select string_agg(c.full_name,'، ' order by c.full_name) as customer_names,
      sum(o.package_count)::integer as package_count
    from public.assignment_stops s
    join public.orders o on o.id=s.order_id
    left join public.customers c on c.id=o.customer_id
    where s.assignment_id=a.id
  ) x on true
  left join public.route_earnings e on e.assignment_id=a.id
  left join public.vehicles v on v.id=a.vehicle_id
  where ds.settlement_date=p_date
  on conflict(settlement_id,assignment_id) do nothing;

  select count(*)::integer into v_count
  from public.daily_settlements where settlement_date=p_date;
  return coalesce(v_count,0);
end $$;

revoke all on function public.manager_closeout_day(date) from public;
grant execute on function public.manager_closeout_day(date) to authenticated;

create or replace function public.driver_request_vehicle_change(p_assignment_id uuid,p_reason text)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_driver uuid;
begin
  v_driver:=public.current_driver_id();
  if v_driver is null then raise exception 'driver_profile_not_found'; end if;
  if nullif(trim(p_reason),'') is null or length(trim(p_reason))>500 then raise exception 'valid_vehicle_change_reason_required'; end if;
  update public.assignments
  set vehicle_change_requested=true,vehicle_change_note=trim(p_reason)
  where id=p_assignment_id and driver_id=v_driver and status in ('offered','accepted');
  if not found then raise exception 'assignment_not_available_for_vehicle_change'; end if;
  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(auth.uid(),v_driver,p_assignment_id,'driver_vehicle_change_requested',jsonb_build_object('reason',trim(p_reason)));
end $$;
revoke all on function public.driver_request_vehicle_change(uuid,text) from public;
grant execute on function public.driver_request_vehicle_change(uuid,text) to authenticated;

do $$
begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='daily_settlements') then
    alter publication supabase_realtime add table public.daily_settlements;
  end if;
end $$;
