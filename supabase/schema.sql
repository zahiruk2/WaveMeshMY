create extension if not exists pgcrypto;

create type public.user_role as enum ('guest', 'consumer', 'admin');
create type public.flood_status as enum ('normal', 'watch', 'warning', 'danger');
create type public.signal_tier as enum ('strong', 'fair', 'dead_zone');
create type public.radio_type as enum ('GSM', 'UMTS', 'LTE', 'NR');

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text,
  role public.user_role not null default 'consumer',
  created_at timestamptz not null default now()
);

create table public.carrier_mnc (
  mnc smallint primary key,
  carrier text not null
);

create table public.towers (
  id bigint generated always as identity primary key,
  mcc smallint not null default 502,
  mnc smallint not null references public.carrier_mnc (mnc),
  radio public.radio_type not null default 'LTE',
  lat double precision not null,
  lon double precision not null,
  district text not null,
  state text not null,
  site_name text,
  range_m integer,
  height_m integer default 30,
  created_at timestamptz not null default now(),
  unique (mnc, radio, lat, lon)
);

create table public.telemetry_logs (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles (id) on delete set null,
  device_label text,
  mcc smallint,
  mnc smallint,
  network_type text,
  signal_dbm integer,
  lat double precision,
  lon double precision,
  recorded_at timestamptz not null default now()
);

create table public.river_gauges (
  id bigint generated always as identity primary key,
  station_code text unique not null,
  station_name text not null,
  river text not null,
  district text not null,
  state text not null,
  lat double precision not null,
  lon double precision not null,
  normal_m double precision,
  alert_m double precision,
  warning_m double precision,
  danger_m double precision,
  created_at timestamptz not null default now()
);

create table public.river_readings (
  id bigint generated always as identity primary key,
  gauge_id bigint not null references public.river_gauges (id) on delete cascade,
  recorded_at timestamptz not null,
  level_m double precision not null,
  unique (gauge_id, recorded_at)
);

create table public.state_flood_status (
  state text primary key,
  status public.flood_status not null default 'normal',
  message text,
  updated_at timestamptz not null default now()
);

create index towers_mnc_idx on public.towers (mnc);
create index towers_geo_idx on public.towers (lat, lon);
create index river_readings_gauge_time_idx on public.river_readings (gauge_id, recorded_at desc);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, role)
  values (new.id, new.email, 'consumer')
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

create or replace function public.current_role()
returns public.user_role
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select role from public.profiles where id = auth.uid()),
    'guest'
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
as $$
  select public.current_role() = 'admin';
$$;

create view public.district_signal_health as
select
  district,
  state,
  count(*) as tower_count,
  count(distinct mnc) as carrier_count,
  array_agg(distinct c.carrier order by c.carrier) as carriers
from public.towers t
join public.carrier_mnc c on c.mnc = t.mnc
group by district, state;

create or replace function public.check_area_signal(
  p_lat double precision,
  p_lon double precision
)
returns table (
  carrier_name text,
  mnc smallint,
  distance_m double precision,
  tier public.signal_tier
)
language sql
stable
security definer
set search_path = public
as $$
  select
    c.carrier,
    c.mnc,
    min(d) as distance_m,
    case
      when min(d) < 3000 then 'strong'::public.signal_tier
      when min(d) < 8000 then 'fair'::public.signal_tier
      else 'dead_zone'::public.signal_tier
    end
  from (
    select
      mnc,
      2 * 6371000 * asin(
        sqrt(
          power(sin(radians(p_lat - lat) / 2), 2) +
          cos(radians(p_lat)) * cos(radians(lat)) *
          power(sin(radians(p_lon - lon) / 2), 2)
        )
      ) as d
    from public.towers
  ) t
  join public.carrier_mnc c on c.mnc = t.mnc
  group by c.carrier, c.mnc
  order by min(d);
$$;
