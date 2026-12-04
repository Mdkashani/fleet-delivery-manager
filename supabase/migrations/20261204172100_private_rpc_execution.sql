-- Keep privileged RPC implementations outside the exposed public API schema.
-- Public entry points remain SECURITY INVOKER wrappers and preserve the existing RPC names.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated, service_role;

alter function public.driver_finish_assignment(uuid, double precision, double precision) set schema private;
alter function public.driver_finish_shift(uuid, double precision, double precision) set schema private;
alter function public.driver_ingest_location_ping(text, uuid, double precision, double precision, double precision, timestamptz) set schema private;
alter function public.driver_request_vehicle_change(uuid, text) set schema private;
alter function public.driver_respond_assignment(uuid, boolean, text) set schema private;
alter function public.driver_respond_branch_support(uuid, boolean) set schema private;
alter function public.driver_start_return(uuid) set schema private;
alter function public.driver_start_shift(double precision, double precision, uuid, uuid) set schema private;
alter function public.driver_update_stop(uuid, text, text, text, double precision, double precision) set schema private;
alter function public.manager_closeout_day(date) set schema private;
alter function public.manager_dispatch_candidates(uuid) set schema private;
alter function public.manager_invite_support_drivers(uuid, uuid[]) set schema private;
alter function public.manager_mark_support_driver_assigned(uuid, uuid) set schema private;
alter function public.manager_request_branch_support(uuid, uuid, integer, text, text) set schema private;
alter function public.manager_resolve_order_branch(uuid) set schema private;
alter function public.manager_review_branch_support(uuid, boolean, text) set schema private;

revoke all on function private.driver_finish_assignment(uuid, double precision, double precision) from public, anon;
revoke all on function private.driver_finish_shift(uuid, double precision, double precision) from public, anon;
revoke all on function private.driver_ingest_location_ping(text, uuid, double precision, double precision, double precision, timestamptz) from public, anon;
revoke all on function private.driver_request_vehicle_change(uuid, text) from public, anon;
revoke all on function private.driver_respond_assignment(uuid, boolean, text) from public, anon;
revoke all on function private.driver_respond_branch_support(uuid, boolean) from public, anon;
revoke all on function private.driver_start_return(uuid) from public, anon;
revoke all on function private.driver_start_shift(double precision, double precision, uuid, uuid) from public, anon;
revoke all on function private.driver_update_stop(uuid, text, text, text, double precision, double precision) from public, anon;
revoke all on function private.manager_closeout_day(date) from public, anon;
revoke all on function private.manager_dispatch_candidates(uuid) from public, anon;
revoke all on function private.manager_invite_support_drivers(uuid, uuid[]) from public, anon;
revoke all on function private.manager_mark_support_driver_assigned(uuid, uuid) from public, anon;
revoke all on function private.manager_request_branch_support(uuid, uuid, integer, text, text) from public, anon;
revoke all on function private.manager_resolve_order_branch(uuid) from public, anon;
revoke all on function private.manager_review_branch_support(uuid, boolean, text) from public, anon;

grant execute on function private.driver_finish_assignment(uuid, double precision, double precision) to authenticated, service_role;
grant execute on function private.driver_finish_shift(uuid, double precision, double precision) to authenticated, service_role;
grant execute on function private.driver_ingest_location_ping(text, uuid, double precision, double precision, double precision, timestamptz) to authenticated, service_role;
grant execute on function private.driver_request_vehicle_change(uuid, text) to authenticated, service_role;
grant execute on function private.driver_respond_assignment(uuid, boolean, text) to authenticated, service_role;
grant execute on function private.driver_respond_branch_support(uuid, boolean) to authenticated, service_role;
grant execute on function private.driver_start_return(uuid) to authenticated, service_role;
grant execute on function private.driver_start_shift(double precision, double precision, uuid, uuid) to authenticated, service_role;
grant execute on function private.driver_update_stop(uuid, text, text, text, double precision, double precision) to authenticated, service_role;
grant execute on function private.manager_closeout_day(date) to authenticated, service_role;
grant execute on function private.manager_dispatch_candidates(uuid) to authenticated, service_role;
grant execute on function private.manager_invite_support_drivers(uuid, uuid[]) to authenticated, service_role;
grant execute on function private.manager_mark_support_driver_assigned(uuid, uuid) to authenticated, service_role;
grant execute on function private.manager_request_branch_support(uuid, uuid, integer, text, text) to authenticated, service_role;
grant execute on function private.manager_resolve_order_branch(uuid) to authenticated, service_role;
grant execute on function private.manager_review_branch_support(uuid, boolean, text) to authenticated, service_role;

create function public.driver_finish_assignment(p_assignment_id uuid, p_lat double precision, p_lng double precision)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_finish_assignment($1,$2,$3); $$;

create function public.driver_finish_shift(p_shift_id uuid, p_lat double precision, p_lng double precision)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_finish_shift($1,$2,$3); $$;

create function public.driver_ingest_location_ping(p_client_ping_id text, p_shift_id uuid, p_lat double precision, p_lng double precision, p_accuracy_m double precision, p_recorded_at timestamptz)
returns uuid language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_ingest_location_ping($1,$2,$3,$4,$5,$6); $$;

create function public.driver_request_vehicle_change(p_assignment_id uuid, p_reason text)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_request_vehicle_change($1,$2); $$;

create function public.driver_respond_assignment(p_assignment_id uuid, p_accept boolean, p_reason text default null)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_respond_assignment($1,$2,$3); $$;

create function public.driver_respond_branch_support(p_invitation_id uuid, p_accept boolean)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_respond_branch_support($1,$2); $$;

create function public.driver_start_return(p_assignment_id uuid)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_start_return($1); $$;

create function public.driver_start_shift(p_lat double precision, p_lng double precision, p_vehicle_id uuid, p_branch_id uuid)
returns uuid language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_start_shift($1,$2,$3,$4); $$;

create function public.driver_update_stop(p_stop_id uuid, p_status text, p_reason text default null, p_driver_note text default null, p_lat double precision default null, p_lng double precision default null)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.driver_update_stop($1,$2,$3,$4,$5,$6); $$;

create function public.manager_closeout_day(p_date date default current_date)
returns integer language sql security invoker set search_path=public,private,pg_temp
as $$ select private.manager_closeout_day($1); $$;

create function public.manager_dispatch_candidates(p_order_id uuid)
returns table(driver_id uuid, driver_name text, phone text, home_branch_id uuid, branch_name text, is_home_branch boolean, dispatch_rank integer, last_dispatch_at timestamptz, operational_status text)
language sql security invoker set search_path=public,private,pg_temp
as $$ select * from private.manager_dispatch_candidates($1); $$;

create function public.manager_invite_support_drivers(p_request_id uuid, p_driver_ids uuid[])
returns integer language sql security invoker set search_path=public,private,pg_temp
as $$ select private.manager_invite_support_drivers($1,$2); $$;

create function public.manager_mark_support_driver_assigned(p_invitation_id uuid, p_assignment_id uuid)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.manager_mark_support_driver_assigned($1,$2); $$;

create function public.manager_request_branch_support(p_order_id uuid, p_target_branch_id uuid, p_driver_count integer default 1, p_cargo_description text default null, p_vehicle_type text default null)
returns uuid language sql security invoker set search_path=public,private,pg_temp
as $$ select private.manager_request_branch_support($1,$2,$3,$4,$5); $$;

create function public.manager_resolve_order_branch(p_order_id uuid)
returns uuid language sql security invoker set search_path=public,private,pg_temp
as $$ select private.manager_resolve_order_branch($1); $$;

create function public.manager_review_branch_support(p_request_id uuid, p_approve boolean, p_note text default null)
returns void language sql security invoker set search_path=public,private,pg_temp
as $$ select private.manager_review_branch_support($1,$2,$3); $$;

revoke all on function public.driver_finish_assignment(uuid, double precision, double precision) from public, anon;
revoke all on function public.driver_finish_shift(uuid, double precision, double precision) from public, anon;
revoke all on function public.driver_ingest_location_ping(text, uuid, double precision, double precision, double precision, timestamptz) from public, anon;
revoke all on function public.driver_request_vehicle_change(uuid, text) from public, anon;
revoke all on function public.driver_respond_assignment(uuid, boolean, text) from public, anon;
revoke all on function public.driver_respond_branch_support(uuid, boolean) from public, anon;
revoke all on function public.driver_start_return(uuid) from public, anon;
revoke all on function public.driver_start_shift(double precision, double precision, uuid, uuid) from public, anon;
revoke all on function public.driver_update_stop(uuid, text, text, text, double precision, double precision) from public, anon;
revoke all on function public.manager_closeout_day(date) from public, anon;
revoke all on function public.manager_dispatch_candidates(uuid) from public, anon;
revoke all on function public.manager_invite_support_drivers(uuid, uuid[]) from public, anon;
revoke all on function public.manager_mark_support_driver_assigned(uuid, uuid) from public, anon;
revoke all on function public.manager_request_branch_support(uuid, uuid, integer, text, text) from public, anon;
revoke all on function public.manager_resolve_order_branch(uuid) from public, anon;
revoke all on function public.manager_review_branch_support(uuid, boolean, text) from public, anon;

grant execute on function public.driver_finish_assignment(uuid, double precision, double precision) to authenticated, service_role;
grant execute on function public.driver_finish_shift(uuid, double precision, double precision) to authenticated, service_role;
grant execute on function public.driver_ingest_location_ping(text, uuid, double precision, double precision, double precision, timestamptz) to authenticated, service_role;
grant execute on function public.driver_request_vehicle_change(uuid, text) to authenticated, service_role;
grant execute on function public.driver_respond_assignment(uuid, boolean, text) to authenticated, service_role;
grant execute on function public.driver_respond_branch_support(uuid, boolean) to authenticated, service_role;
grant execute on function public.driver_start_return(uuid) to authenticated, service_role;
grant execute on function public.driver_start_shift(double precision, double precision, uuid, uuid) to authenticated, service_role;
grant execute on function public.driver_update_stop(uuid, text, text, text, double precision, double precision) to authenticated, service_role;
grant execute on function public.manager_closeout_day(date) to authenticated, service_role;
grant execute on function public.manager_dispatch_candidates(uuid) to authenticated, service_role;
grant execute on function public.manager_invite_support_drivers(uuid, uuid[]) to authenticated, service_role;
grant execute on function public.manager_mark_support_driver_assigned(uuid, uuid) to authenticated, service_role;
grant execute on function public.manager_request_branch_support(uuid, uuid, integer, text, text) to authenticated, service_role;
grant execute on function public.manager_resolve_order_branch(uuid) to authenticated, service_role;
grant execute on function public.manager_review_branch_support(uuid, boolean, text) to authenticated, service_role;
