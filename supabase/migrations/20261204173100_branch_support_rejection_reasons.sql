-- Store structured reasons when a target branch manager rejects a support request.
alter table public.branch_support_requests
  add column if not exists review_reason_code text;

alter table public.branch_support_requests
  drop constraint if exists branch_support_requests_review_reason_code_check;
alter table public.branch_support_requests
  add constraint branch_support_requests_review_reason_code_check
  check (review_reason_code is null or review_reason_code in (
    'staff_shortage',
    'active_workload',
    'vehicle_unavailable',
    'cargo_capacity',
    'outside_service_area',
    'other'
  ));

create or replace function private.manager_review_branch_support(
  p_request_id uuid,
  p_approve boolean,
  p_note text,
  p_reason_code text
)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare v_target uuid;
begin
  if not public.is_manager() then raise exception 'manager_only'; end if;
  select target_branch_id into v_target
  from public.branch_support_requests
  where id=p_request_id and status='pending'
  for update;
  if not found then raise exception 'request_not_pending'; end if;
  if not public.is_branch_manager(v_target) then raise exception 'target_branch_manager_required'; end if;

  if not p_approve and p_reason_code not in (
    'staff_shortage','active_workload','vehicle_unavailable','cargo_capacity','outside_service_area','other'
  ) then
    raise exception 'rejection_reason_required';
  end if;

  update public.branch_support_requests
  set status=case when p_approve then 'approved' else 'rejected' end,
      reviewed_by=auth.uid(),
      reviewed_at=now(),
      review_note=nullif(trim(coalesce(p_note,'')),''),
      review_reason_code=case when p_approve then null else p_reason_code end
  where id=p_request_id;
end;
$$;

-- Backward-compatible three-argument private RPC defaults a legacy rejection to "other".
create or replace function private.manager_review_branch_support(
  p_request_id uuid,
  p_approve boolean,
  p_note text default null
)
returns void
language sql
security definer
set search_path=public,pg_temp
as $$
  select private.manager_review_branch_support($1,$2,$3,case when $2 then null else 'other' end);
$$;

create or replace function public.manager_review_branch_support(
  p_request_id uuid,
  p_approve boolean,
  p_note text,
  p_reason_code text
)
returns void
language sql
security invoker
set search_path=public,private,pg_temp
as $$
  select private.manager_review_branch_support($1,$2,$3,$4);
$$;
revoke all on function private.manager_review_branch_support(uuid,boolean,text,text) from public,anon;
grant execute on function private.manager_review_branch_support(uuid,boolean,text,text) to authenticated,service_role;
revoke all on function public.manager_review_branch_support(uuid,boolean,text,text) from public,anon;
grant execute on function public.manager_review_branch_support(uuid,boolean,text,text) to authenticated,service_role;
