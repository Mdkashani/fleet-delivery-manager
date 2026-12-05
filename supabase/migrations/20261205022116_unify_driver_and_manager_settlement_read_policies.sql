drop policy if exists "manager daily settlement read" on public.daily_settlements;
drop policy if exists driver_read_own_daily_settlements on public.daily_settlements;
create policy daily_settlements_read
on public.daily_settlements
for select
to authenticated
using (
  (select public.is_manager())
  or driver_id = (select public.current_driver_id())
);

drop policy if exists "manager daily settlement items read" on public.daily_settlement_items;
drop policy if exists driver_read_own_daily_settlement_items on public.daily_settlement_items;
create policy daily_settlement_items_read
on public.daily_settlement_items
for select
to authenticated
using (
  (select public.is_manager())
  or exists (
    select 1
    from public.daily_settlements ds
    where ds.id = settlement_id
      and ds.driver_id = (select public.current_driver_id())
  )
);
