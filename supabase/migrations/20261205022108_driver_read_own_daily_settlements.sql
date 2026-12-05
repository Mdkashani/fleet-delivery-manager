drop policy if exists driver_read_own_daily_settlements on public.daily_settlements;
create policy driver_read_own_daily_settlements
on public.daily_settlements
for select
to authenticated
using (driver_id = (select public.current_driver_id()));

drop policy if exists driver_read_own_daily_settlement_items on public.daily_settlement_items;
create policy driver_read_own_daily_settlement_items
on public.daily_settlement_items
for select
to authenticated
using (
  exists (
    select 1
    from public.daily_settlements ds
    where ds.id = settlement_id
      and ds.driver_id = (select public.current_driver_id())
  )
);

grant select on public.daily_settlements, public.daily_settlement_items to authenticated;
