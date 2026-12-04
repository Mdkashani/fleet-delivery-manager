-- Make manual dispatch a single transaction with authoritative server-side validation.
create or replace function private.manager_create_manual_assignment(
  p_dispatch_branch_id uuid,
  p_driver_id uuid,
  p_vehicle_id uuid,
  p_order_ids uuid[],
  p_cargo_weight_kg numeric default null,
  p_cargo_volume_l numeric default null,
  p_cargo_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path=public,private,pg_temp
as $$
declare
  v_home_branch uuid;
  v_shift_id uuid;
  v_assignment_id uuid;
  v_invitation_id uuid;
  v_order_count integer;
begin
  if auth.uid() is null or not public.is_manager() then
    raise exception 'manager_only';
  end if;
  if not public.is_branch_manager(p_dispatch_branch_id) then
    raise exception 'source_branch_manager_required';
  end if;
  if p_cargo_weight_kg is not null and p_cargo_weight_kg < 0 then
    raise exception 'invalid_cargo_weight';
  end if;
  if p_cargo_volume_l is not null and p_cargo_volume_l < 0 then
    raise exception 'invalid_cargo_volume';
  end if;
  if coalesce(cardinality(p_order_ids),0)=0 then
    raise exception 'orders_required';
  end if;
  if (select count(*) from unnest(p_order_ids) x) <>
     (select count(distinct x) from unnest(p_order_ids) x) then
    raise exception 'duplicate_order_ids';
  end if;
  if not exists(
    select 1 from public.branches b
    where b.id=p_dispatch_branch_id and b.is_active and b.dispatch_enabled
  ) then
    raise exception 'branch_dispatch_disabled';
  end if;

  -- Lock every selected order before validating to prevent concurrent double dispatch.
  perform 1 from public.orders o
  where o.id = any(p_order_ids)
  order by o.id
  for update;
  select count(*)::integer into v_order_count
  from public.orders o
  where o.id = any(p_order_ids);
  if v_order_count <> cardinality(p_order_ids) then
    raise exception 'order_not_found';
  end if;
  if exists(
    select 1 from public.orders o
    where o.id = any(p_order_ids)
      and (o.status <> 'ready' or o.serving_branch_id is distinct from p_dispatch_branch_id)
  ) then
    raise exception 'orders_must_be_ready_for_dispatch_branch';
  end if;

  select d.home_branch_id into v_home_branch
  from public.drivers d
  where d.id=p_driver_id
    and d.is_active
    and d.operational_status in ('present','available')
  for update;
  if not found or v_home_branch is null then
    raise exception 'driver_not_available';
  end if;

  select s.id into v_shift_id
  from public.shifts s
  where s.driver_id=p_driver_id
    and s.branch_id=v_home_branch
    and s.status='active'
  order by s.started_at desc
  limit 1
  for update;
  if v_shift_id is null then
    raise exception 'driver_active_home_branch_shift_required';
  end if;

  if p_vehicle_id is null or not exists(
    select 1 from public.vehicles v
    where v.id=p_vehicle_id and v.driver_id=p_driver_id and v.is_active
  ) then
    raise exception 'vehicle_not_assigned_to_driver';
  end if;

  if v_home_branch <> p_dispatch_branch_id then
    if cardinality(p_order_ids) <> 1 then
      raise exception 'support_driver_must_be_assigned_to_invited_order_only';
    end if;
    select i.id into v_invitation_id
    from public.branch_support_request_drivers i
    join public.branch_support_requests r on r.id=i.request_id
    where i.driver_id=p_driver_id
      and i.status='accepted'
      and r.status='approved'
      and r.source_branch_id=p_dispatch_branch_id
      and r.target_branch_id=v_home_branch
      and r.order_id=p_order_ids[1]
    for update of i;
    if v_invitation_id is null then
      raise exception 'accepted_support_invitation_required_for_exact_order';
    end if;
  end if;

  insert into public.assignments(
    driver_id,shift_id,vehicle_id,dispatch_branch_id,
    cargo_weight_kg,cargo_volume_l,cargo_notes,status
  ) values (
    p_driver_id,v_shift_id,p_vehicle_id,p_dispatch_branch_id,
    p_cargo_weight_kg,p_cargo_volume_l,nullif(trim(coalesce(p_cargo_notes,'')),''),'offered'
  ) returning id into v_assignment_id;

  insert into public.assignment_stops(assignment_id,order_id,stop_order,status)
  select v_assignment_id,x.order_id,x.ordinality::integer,'pending'
  from unnest(p_order_ids) with ordinality as x(order_id,ordinality);

  update public.orders set status='assigned'
  where id=any(p_order_ids);

  update public.drivers
  set operational_status='assigned',last_dispatch_at=now()
  where id=p_driver_id;

  insert into public.audit_events(actor_id,driver_id,assignment_id,event_type,event_data)
  values(
    auth.uid(),p_driver_id,v_assignment_id,'manager_manual_dispatch',
    jsonb_build_object(
      'dispatch_branch_id',p_dispatch_branch_id,
      'vehicle_id',p_vehicle_id,
      'cargo_weight_kg',p_cargo_weight_kg,
      'cargo_volume_l',p_cargo_volume_l,
      'order_ids',to_jsonb(p_order_ids),
      'support_invitation_id',v_invitation_id
    )
  );

  return v_assignment_id;
end;
$$;

revoke all on function private.manager_create_manual_assignment(uuid,uuid,uuid,uuid[],numeric,numeric,text) from public,anon;
grant execute on function private.manager_create_manual_assignment(uuid,uuid,uuid,uuid[],numeric,numeric,text) to authenticated,service_role;

create or replace function public.manager_create_manual_assignment(
  p_dispatch_branch_id uuid,
  p_driver_id uuid,
  p_vehicle_id uuid,
  p_order_ids uuid[],
  p_cargo_weight_kg numeric default null,
  p_cargo_volume_l numeric default null,
  p_cargo_notes text default null
)
returns uuid
language sql
security invoker
set search_path=public,private,pg_temp
as $$
  select private.manager_create_manual_assignment($1,$2,$3,$4,$5,$6,$7);
$$;

revoke all on function public.manager_create_manual_assignment(uuid,uuid,uuid,uuid[],numeric,numeric,text) from public,anon;
grant execute on function public.manager_create_manual_assignment(uuid,uuid,uuid,uuid[],numeric,numeric,text) to authenticated,service_role;
