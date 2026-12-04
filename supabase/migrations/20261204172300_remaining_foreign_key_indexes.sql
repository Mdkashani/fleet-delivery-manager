-- Final three foreign-key indexes identified by the advisor after the first index pass.
create index if not exists assignment_stops_order_id_fk_idx on public.assignment_stops(order_id);
create index if not exists daily_settlement_items_assignment_id_fk_idx on public.daily_settlement_items(assignment_id);
create index if not exists daily_settlements_driver_id_fk_idx on public.daily_settlements(driver_id);
