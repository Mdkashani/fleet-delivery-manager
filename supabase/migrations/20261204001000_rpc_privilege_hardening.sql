-- Harden the exposed RPC surface after the branch workflow migrations.
-- Application RPCs remain authenticated-only and enforce ownership/manager scope internally.
-- Trigger functions are never directly callable through PostgREST.
create schema if not exists private;
revoke all on schema private from public,anon;
grant usage on schema private to authenticated;

-- This helper is used only by the RLS policy on branch_support_requests.
-- Keep it outside the exposed public API schema.
create or replace function private.driver_has_support_invitation(p_request_id uuid)
returns boolean language sql stable security definer
set search_path=public,pg_temp
as $$
 select exists(
   select 1 from public.branch_support_request_drivers s
   join public.drivers d on d.id=s.driver_id
   where s.request_id=p_request_id and d.user_id=auth.uid()
 );
$$;
revoke all on function private.driver_has_support_invitation(uuid) from public,anon;
grant execute on function private.driver_has_support_invitation(uuid) to authenticated;

drop policy if exists branch_support_driver_request_read on public.branch_support_requests;
create policy branch_support_driver_request_read on public.branch_support_requests
 for select to authenticated using (private.driver_has_support_invitation(id));
drop function if exists public.driver_has_support_invitation(uuid);

-- This helper does not need SECURITY DEFINER: manager RLS on the membership table
-- already allows managers to read the mapping, and it always filters by auth.uid().
create or replace function public.is_branch_manager(p_branch_id uuid)
returns boolean language sql stable security invoker
set search_path=public,pg_temp
as $$
 select exists(
   select 1 from public.branch_manager_members m
   where m.branch_id=p_branch_id and m.user_id=auth.uid() and m.is_active
 );
$$;
revoke all on function public.is_branch_manager(uuid) from public,anon;
grant execute on function public.is_branch_manager(uuid) to authenticated;

-- Trigger-only functions: execution privileges are not required by callers once triggers exist.
revoke all on function public.validate_assignment_home_branch() from public,anon,authenticated;
revoke all on function public.validate_assignment_stop_branch() from public,anon,authenticated;
revoke all on function public.mark_support_invitation_assigned_from_stop() from public,anon,authenticated;

-- Remove anonymous execution from authenticated workflow RPCs, then grant only the
-- signed-in role. Each function independently validates driver ownership or manager scope.
revoke all on function public.driver_finish_assignment(uuid) from public,anon,authenticated;
revoke all on function public.driver_finish_assignment(uuid,double precision,double precision) from public,anon;
revoke all on function public.driver_finish_shift(uuid,double precision,double precision) from public,anon;
revoke all on function public.driver_ingest_location_ping(text,uuid,double precision,double precision,double precision,timestamptz) from public,anon;
revoke all on function public.driver_request_vehicle_change(uuid,text) from public,anon;
revoke all on function public.driver_respond_assignment(uuid,boolean,text) from public,anon;
revoke all on function public.driver_respond_branch_support(uuid,boolean) from public,anon;
revoke all on function public.driver_start_return(uuid) from public,anon;
revoke all on function public.driver_start_shift(double precision,double precision,uuid,uuid) from public,anon;
revoke all on function public.driver_update_stop(uuid,text,text,text,double precision,double precision) from public,anon;
revoke all on function public.manager_closeout_day(date) from public,anon;
revoke all on function public.manager_dispatch_candidates(uuid) from public,anon;
revoke all on function public.manager_invite_support_drivers(uuid,uuid[]) from public,anon;
revoke all on function public.manager_mark_support_driver_assigned(uuid,uuid) from public,anon;
revoke all on function public.manager_request_branch_support(uuid,uuid,integer,text,text) from public,anon;
revoke all on function public.manager_resolve_order_branch(uuid) from public,anon;
revoke all on function public.manager_review_branch_support(uuid,boolean,text) from public,anon;

grant execute on function public.driver_finish_assignment(uuid,double precision,double precision) to authenticated;
grant execute on function public.driver_finish_shift(uuid,double precision,double precision) to authenticated;
grant execute on function public.driver_ingest_location_ping(text,uuid,double precision,double precision,double precision,timestamptz) to authenticated;
grant execute on function public.driver_request_vehicle_change(uuid,text) to authenticated;
grant execute on function public.driver_respond_assignment(uuid,boolean,text) to authenticated;
grant execute on function public.driver_respond_branch_support(uuid,boolean) to authenticated;
grant execute on function public.driver_start_return(uuid) to authenticated;
grant execute on function public.driver_start_shift(double precision,double precision,uuid,uuid) to authenticated;
grant execute on function public.driver_update_stop(uuid,text,text,text,double precision,double precision) to authenticated;
grant execute on function public.manager_closeout_day(date) to authenticated;
grant execute on function public.manager_dispatch_candidates(uuid) to authenticated;
grant execute on function public.manager_invite_support_drivers(uuid,uuid[]) to authenticated;
grant execute on function public.manager_mark_support_driver_assigned(uuid,uuid) to authenticated;
grant execute on function public.manager_request_branch_support(uuid,uuid,integer,text,text) to authenticated;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated;
grant execute on function public.manager_review_branch_support(uuid,boolean,text) to authenticated;
