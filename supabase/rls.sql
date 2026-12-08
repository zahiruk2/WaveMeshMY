alter table public.profiles enable row level security;
alter table public.towers enable row level security;
alter table public.telemetry_logs enable row level security;
alter table public.river_gauges enable row level security;
alter table public.river_readings enable row level security;
alter table public.state_flood_status enable row level security;
alter table public.carrier_mnc enable row level security;

create policy profiles_self_read on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.is_admin());

create policy profiles_self_update on public.profiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid() and role = (select role from public.profiles where id = auth.uid()));

create policy carrier_mnc_public_read on public.carrier_mnc
  for select to anon, authenticated
  using (true);

create policy towers_admin_read on public.towers
  for select to authenticated
  using (public.is_admin());

create policy telemetry_own_insert on public.telemetry_logs
  for insert to authenticated
  with check (user_id = auth.uid() or user_id is null);

create policy telemetry_own_read on public.telemetry_logs
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create policy gauges_admin_read on public.river_gauges
  for select to authenticated
  using (public.is_admin());

create policy readings_admin_read on public.river_readings
  for select to authenticated
  using (public.is_admin());

create policy gauges_admin_write on public.river_gauges
  for insert to authenticated
  with check (public.is_admin());

create policy readings_admin_write on public.river_readings
  for insert to authenticated
  with check (public.is_admin());

create policy flood_status_public_read on public.state_flood_status
  for select to anon, authenticated
  using (true);

create policy flood_status_admin_write on public.state_flood_status
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

grant select on public.carrier_mnc to anon, authenticated;
grant select on public.state_flood_status to anon, authenticated;
grant select on public.district_signal_health to anon, authenticated;
grant execute on function public.check_area_signal(double precision, double precision) to anon, authenticated;
grant execute on function public.current_role() to anon, authenticated;
