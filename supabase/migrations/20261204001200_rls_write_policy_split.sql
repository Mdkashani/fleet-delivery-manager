-- Keep manager write access while removing duplicate permissive SELECT policies.\ndrop policy if exists "manager stop writes" on public.assignment_stops;
create policy manager_stop_insert on public.assignment_stops for insert to authenticated with check ((select public.is_manager()));
create policy manager_stop_update on public.assignment_stops for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_stop_delete on public.assignment_stops for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager assignment writes" on public.assignments;
create policy manager_assignment_insert on public.assignments for insert to authenticated with check ((select public.is_manager()));
create policy manager_assignment_update on public.assignments for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_assignment_delete on public.assignments for delete to authenticated using ((select public.is_manager()));

drop policy if exists "branch_manager_members_manager_write" on public.branch_manager_members;
create policy branch_manager_member_insert on public.branch_manager_members for insert to authenticated with check ((select public.is_manager()));
create policy branch_manager_member_update on public.branch_manager_members for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy branch_manager_member_delete on public.branch_manager_members for delete to authenticated using ((select public.is_manager()));

drop policy if exists "branches_manager_write" on public.branches;
create policy branches_manager_insert on public.branches for insert to authenticated with check ((select public.is_manager()));
create policy branches_manager_update on public.branches for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy branches_manager_delete on public.branches for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager customer writes" on public.customers;
create policy manager_customer_insert on public.customers for insert to authenticated with check ((select public.is_manager()));
create policy manager_customer_update on public.customers for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_customer_delete on public.customers for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager daily settlement items write" on public.daily_settlement_items;
create policy manager_daily_settlement_item_insert on public.daily_settlement_items for insert to authenticated with check ((select public.is_manager()));
create policy manager_daily_settlement_item_update on public.daily_settlement_items for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_daily_settlement_item_delete on public.daily_settlement_items for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager daily settlement write" on public.daily_settlements;
create policy manager_daily_settlement_insert on public.daily_settlements for insert to authenticated with check ((select public.is_manager()));
create policy manager_daily_settlement_update on public.daily_settlements for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_daily_settlement_delete on public.daily_settlements for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager rates writes" on public.driver_route_rates;
create policy manager_route_rate_insert on public.driver_route_rates for insert to authenticated with check ((select public.is_manager()));
create policy manager_route_rate_update on public.driver_route_rates for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_route_rate_delete on public.driver_route_rates for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager driver writes" on public.drivers;
create policy manager_driver_insert on public.drivers for insert to authenticated with check ((select public.is_manager()));
create policy manager_driver_update on public.drivers for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_driver_delete on public.drivers for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager order writes" on public.orders;
create policy manager_order_insert on public.orders for insert to authenticated with check ((select public.is_manager()));
create policy manager_order_update on public.orders for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_order_delete on public.orders for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager profile writes" on public.profiles;
create policy manager_profile_insert on public.profiles for insert to authenticated with check ((select public.is_manager()));
create policy manager_profile_update on public.profiles for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_profile_delete on public.profiles for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager alert writes" on public.route_alerts;
create policy manager_route_alert_insert on public.route_alerts for insert to authenticated with check ((select public.is_manager()));
create policy manager_route_alert_update on public.route_alerts for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_route_alert_delete on public.route_alerts for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager earning writes" on public.route_earnings;
create policy manager_route_earning_insert on public.route_earnings for insert to authenticated with check ((select public.is_manager()));
create policy manager_route_earning_update on public.route_earnings for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_route_earning_delete on public.route_earnings for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager geofence write" on public.store_geofence;
create policy manager_store_geofence_insert on public.store_geofence for insert to authenticated with check ((select public.is_manager()));
create policy manager_store_geofence_update on public.store_geofence for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_store_geofence_delete on public.store_geofence for delete to authenticated using ((select public.is_manager()));

drop policy if exists "manager vehicle writes" on public.vehicles;
create policy manager_vehicle_insert on public.vehicles for insert to authenticated with check ((select public.is_manager()));
create policy manager_vehicle_update on public.vehicles for update to authenticated using ((select public.is_manager())) with check ((select public.is_manager()));
create policy manager_vehicle_delete on public.vehicles for delete to authenticated using ((select public.is_manager()));

-- A single SELECT policy covers both the invited courier and the two branch managers.
drop policy if exists branch_support_driver_request_read on public.branch_support_requests;
drop policy if exists branch_support_manager_access on public.branch_support_requests;
create policy branch_support_request_visible_to_invited_driver_or_branch_manager
 on public.branch_support_requests for select to authenticated using (
   private.driver_has_support_invitation(id)
   or (
     (select public.is_manager())
     and (
       public.is_branch_manager(source_branch_id)
       or public.is_branch_manager(target_branch_id)
     )
   )
 );
