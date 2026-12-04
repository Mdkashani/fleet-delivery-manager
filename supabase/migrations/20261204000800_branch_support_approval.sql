-- Explicit inter-branch assistance approval workflow.
create table if not exists public.branch_support_requests (
 id uuid primary key default gen_random_uuid(),
 requesting_manager_id uuid not null references auth.users(id),
 source_branch_id uuid not null references public.branches(id),
 target_branch_id uuid not null references public.branches(id),
 order_id uuid not null references public.orders(id),
 requested_driver_count integer not null default 1 check(requested_driver_count between 1 and 20),
 cargo_description text,
 vehicle_type text check(vehicle_type is null or vehicle_type in ('motorcycle','pickup','other')),
 status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled','fulfilled')),
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text,
 created_at timestamptz not null default now(),
 check(source_branch_id <> target_branch_id)
);

create table if not exists public.branch_support_request_drivers (
 id uuid primary key default gen_random_uuid(),
 request_id uuid not null references public.branch_support_requests(id) on delete cascade,
 driver_id uuid not null references public.drivers(id),
 status text not null default 'invited' check(status in ('invited','accepted','declined','expired','assigned')),
 invited_at timestamptz not null default now(),
 responded_at timestamptz,
 unique(request_id,driver_id)
);

alter table public.branch_support_requests enable row level security;
alter table public.branch_support_request_drivers enable row level security;
drop policy if exists branch_support_manager_access on public.branch_support_requests;
create policy branch_support_manager_access on public.branch_support_requests for all to authenticated
 using ((select public.is_manager())) with check ((select public.is_manager()));
drop policy if exists branch_support_driver_read on public.branch_support_request_drivers;
create policy branch_support_driver_read on public.branch_support_request_drivers for select to authenticated using (
 exists(select 1 from public.drivers d where d.id=driver_id and d.user_id=auth.uid())
 or (select public.is_manager())
);
grant select,insert,update,delete on public.branch_support_requests to authenticated;
grant select on public.branch_support_request_drivers to authenticated;

-- The requesting operator can create a request, but cannot invite or assign a remote driver.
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
 if v_source=p_target_branch_id then raise exception 'support_branch_must_differ'; end if;
 if not exists(select 1 from public.branches where id=p_target_branch_id and is_active) then raise exception 'target_branch_inactive'; end if;
 insert into public.branch_support_requests(requesting_manager_id,source_branch_id,target_branch_id,order_id,requested_driver_count,cargo_description,vehicle_type)
 values(auth.uid(),v_source,p_target_branch_id,p_driver_count,p_cargo_description,p_vehicle_type) returning id into v_id;
 return v_id;
end $$;
revoke all on function public.manager_request_branch_support(uuid,uuid,integer,text,text) from public;
grant execute on function public.manager_request_branch_support(uuid,uuid,integer,text,text) to authenticated;

-- Only a manager may approve/reject. Approval does NOT automatically invite drivers.
create or replace function public.manager_review_branch_support(p_request_id uuid,p_approve boolean,p_note text default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 update public.branch_support_requests set status=case when p_approve then 'approved' else 'rejected' end,
 reviewed_by=auth.uid(),reviewed_at=now(),review_note=p_note
 where id=p_request_id and status='pending';
 if not found then raise exception 'request_not_pending'; end if;
end $$;
revoke all on function public.manager_review_branch_support(uuid,boolean,text) from public;
grant execute on function public.manager_review_branch_support(uuid,boolean,text) to authenticated;

-- After approval, an operator explicitly selects drivers from the target branch to invite.
-- Invited drivers are limited to that branch and must be present/available.
create or replace function public.manager_invite_support_drivers(p_request_id uuid,p_driver_ids uuid[])
returns integer language plpgsql security definer set search_path=public,pg_temp as $$
declare v_req public.branch_support_requests%rowtype; declare v_id uuid; declare v_count integer:=0;
begin
 if not public.is_manager() then raise exception 'manager_only'; end if;
 select * into v_req from public.branch_support_requests where id=p_request_id for update;
 if not found or v_req.status<>'approved' then raise exception 'support_not_approved'; end if;
 if coalesce(array_length(p_driver_ids,1),0)=0 then raise exception 'drivers_required'; end if;
 if array_length(p_driver_ids,1)>v_req.requested_driver_count then raise exception 'too_many_drivers'; end if;
 foreach v_id in array p_driver_ids loop
  if not exists(select 1 from public.drivers d where d.id=v_id and d.home_branch_id=v_req.target_branch_id and d.is_active and d.operational_status in ('present','available')) then
   raise exception 'driver_not_available_in_target_branch';
  end if;
  insert into public.branch_support_request_drivers(request_id,driver_id) values(p_request_id,v_id)
  on conflict(request_id,driver_id) do nothing;
  v_count:=v_count+1;
 end loop;
 return v_count;
end $$;
revoke all on function public.manager_invite_support_drivers(uuid,uuid[]) from public;
grant execute on function public.manager_invite_support_drivers(uuid,uuid[]) to authenticated;

-- A driver can accept/decline only their own invitation. Acceptance is not assignment;
-- the operator must still manually assign the driver to the mission.
create or replace function public.driver_respond_branch_support(p_invitation_id uuid,p_accept boolean)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 update public.branch_support_request_drivers s set status=case when p_accept then 'accepted' else 'declined' end,responded_at=now()
 from public.drivers d where s.id=p_invitation_id and s.driver_id=d.id and d.user_id=auth.uid() and s.status='invited';
 if not found then raise exception 'invitation_not_found_or_not_yours'; end if;
end $$;
revoke all on function public.driver_respond_branch_support(uuid,boolean) from public;
grant execute on function public.driver_respond_branch_support(uuid,boolean) to authenticated;

create index if not exists branch_support_queue_idx on public.branch_support_requests(target_branch_id,status,created_at);
create index if not exists branch_support_invite_idx on public.branch_support_request_drivers(driver_id,status);