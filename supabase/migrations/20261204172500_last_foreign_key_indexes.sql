-- Resolve the final advisor findings for foreign-key coverage.
create index if not exists assignment_stops_order_id_fk_idx on public.assignment_stops(order_id);
create index if not exists daily_settlement_items_assignment_id_fk_idx on public.daily_settlement_items(assignment_id);
create index if not exists daily_settlements_driver_id_fk_idx on public.daily_settlements(driver_id);
