-- Persist a driver's reason when declining a cross-branch support invitation.
alter table public.branch_support_request_drivers
  add column if not exists response_reason text;

create or replace function private.driver_respond_branch_support(
  p_invitation_id uuid,
  p_accept boolean,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_driver uuid;
begin
  v_driver := public.current_driver_id();
  if v_driver is null then
    raise exception 'driver_profile_not_found';
  end if;

  if not p_accept and nullif(trim(coalesce(p_reason, '')), '') is null then
    raise exception 'decline_reason_required';
  end if;

  update public.branch_support_request_drivers s
  set status = case when p_accept then 'accepted' else 'declined' end,
      responded_at = now(),
      response_reason = case when p_accept then null else trim(p_reason) end
  from public.drivers d
  where s.id = p_invitation_id
    and s.driver_id = d.id
    and d.id = v_driver
    and s.status = 'invited'
    and exists (
      select 1
      from public.branch_support_requests r
      where r.id = s.request_id
        and r.status = 'approved'
        and r.target_branch_id = d.home_branch_id
    )
    and d.is_active
    and d.operational_status in ('present', 'available')
    and exists (
      select 1
      from public.shifts sh
      where sh.driver_id = d.id
        and sh.status = 'active'
        and sh.branch_id = d.home_branch_id
    );

  if not found then
    raise exception 'invitation_not_found_or_not_yours';
  end if;
end
$function$;

-- Preserve the existing two-argument API for acceptance; a decline without a reason fails closed.
create or replace function private.driver_respond_branch_support(
  p_invitation_id uuid,
  p_accept boolean
)
returns void
language sql
security definer
set search_path = public, pg_temp
as $function$
  select private.driver_respond_branch_support($1, $2, null);
$function$;

create or replace function public.driver_respond_branch_support(
  p_invitation_id uuid,
  p_accept boolean,
  p_reason text
)
returns void
language sql
security invoker
set search_path = public, private, pg_temp
as $function$
  select private.driver_respond_branch_support($1, $2, $3);
$function$;

create or replace function public.driver_respond_branch_support(
  p_invitation_id uuid,
  p_accept boolean
)
returns void
language sql
security invoker
set search_path = public, private, pg_temp
as $function$
  select private.driver_respond_branch_support($1, $2, null);
$function$;

revoke all on function private.driver_respond_branch_support(uuid, boolean, text) from public, anon;
revoke all on function private.driver_respond_branch_support(uuid, boolean) from public, anon;
grant execute on function private.driver_respond_branch_support(uuid, boolean, text) to authenticated, service_role;
grant execute on function private.driver_respond_branch_support(uuid, boolean) to authenticated, service_role;
revoke all on function public.driver_respond_branch_support(uuid, boolean, text) from public, anon;
revoke all on function public.driver_respond_branch_support(uuid, boolean) from public, anon;
grant execute on function public.driver_respond_branch_support(uuid, boolean, text) to authenticated, service_role;
grant execute on function public.driver_respond_branch_support(uuid, boolean) to authenticated, service_role;
