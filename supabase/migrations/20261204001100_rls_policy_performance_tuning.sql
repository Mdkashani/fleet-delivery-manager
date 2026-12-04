-- Avoid evaluating auth.uid() once per row in the two driver-facing policies.
drop policy if exists branch_support_driver_read on public.branch_support_request_drivers;
create policy branch_support_driver_read on public.branch_support_request_drivers
 for select to authenticated using (
   exists(select 1 from public.drivers d where d.id=driver_id and d.user_id=(select auth.uid()))
   or exists(select 1 from public.branch_support_requests r
     where r.id=request_id and (public.is_branch_manager(r.source_branch_id) or public.is_branch_manager(r.target_branch_id)))
 );

drop policy if exists branches_visible_to_authenticated_drivers on public.branches;
create policy branches_visible_to_authenticated_drivers on public.branches
 for select to authenticated using (
   is_active and (
     (select public.is_manager()) or
     exists(select 1 from public.drivers d where d.home_branch_id=branches.id and d.user_id=(select auth.uid()))
   )
 );
