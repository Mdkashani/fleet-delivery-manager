-- Forward-only migration: per-driver tip accounting.
alter table public.route_earnings add column if not exists tip_toman bigint not null default 0 check (tip_toman >= 0);
comment on column public.route_earnings.tip_toman is 'Driver tip recorded separately from route fare, in Toman.';
