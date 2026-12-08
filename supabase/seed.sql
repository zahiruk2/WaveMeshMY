insert into public.carrier_mnc (mnc, carrier) values
  (12, 'Maxis'),
  (17, 'Maxis'),
  (19, 'CelcomDigi'),
  (16, 'CelcomDigi'),
  (10, 'CelcomDigi'),
  (18, 'U Mobile'),
  (153, 'Unifi'),
  (11, 'Unifi'),
  (152, 'Yes')
on conflict (mnc) do nothing;

insert into public.towers (mnc, radio, lat, lon, district, state, site_name, range_m) values
  (12,  'LTE', 2.9210, 101.6770, 'Putrajaya',    'Putrajaya', 'PJC-MAX-01', 800),
  (12,  'LTE', 2.9070, 101.6900, 'Putrajaya',    'Putrajaya', 'PJC-MAX-02', 650),
  (17,  'LTE', 2.9255, 101.6892, 'Putrajaya',    'Putrajaya', 'PJC-MAX-03', 700),
  (19,  'LTE', 2.9142, 101.6815, 'Putrajaya',    'Putrajaya', 'PJC-CDG-01', 900),
  (16,  'LTE', 2.9280, 101.6710, 'Putrajaya',    'Putrajaya', 'PJC-CDG-02', 750),
  (10,  'UMTS', 2.9085, 101.6990, 'Putrajaya',   'Putrajaya', 'PJC-CDG-03', 600),
  (18,  'LTE', 2.9160, 101.6740, 'Putrajaya',    'Putrajaya', 'PJC-UMB-01', 700),
  (153, 'LTE', 2.9235, 101.6960, 'Putrajaya',    'Putrajaya', 'PJC-UNI-01', 500),
  (11,  'GSM', 2.9100, 101.6850, 'Putrajaya',    'Putrajaya', 'PJC-UNI-02', 400),
  (152, 'NR',  2.9195, 101.6660, 'Putrajaya',    'Putrajaya', 'PJC-YES-01', 1200),
  (12,  'LTE', 1.5332, 103.6610, 'Skudai',       'Johor',     'SKD-MAX-01', 850),
  (17,  'LTE', 1.5410, 103.6520, 'Skudai',       'Johor',     'SKD-MAX-02', 700),
  (19,  'LTE', 1.5280, 103.6680, 'Skudai',       'Johor',     'SKD-CDG-01', 800),
  (16,  'LTE', 1.5375, 103.6730, 'Skudai',       'Johor',     'SKD-CDG-02', 900),
  (10,  'UMTS', 1.5220, 103.6550, 'Skudai',      'Johor',     'SKD-CDG-03', 500),
  (18,  'LTE', 1.5340, 103.6480, 'Skudai',       'Johor',     'SKD-UMB-01', 750),
  (153, 'LTE', 1.5450, 103.6600, 'Skudai',       'Johor',     'SKD-UNI-01', 450),
  (11,  'GSM', 1.5290, 103.6400, 'Skudai',       'Johor',     'SKD-UNI-02', 400),
  (152, 'NR',  1.5360, 103.6800, 'Skudai',       'Johor',     'SKD-YES-01', 1300),
  (12,  'LTE', 1.4927, 103.7414, 'Johor Bahru',  'Johor',     'JHR-MAX-01', 900),
  (19,  'LTE', 1.4980, 103.7380, 'Johor Bahru',  'Johor',     'JHR-CDG-01', 850),
  (18,  'LTE', 1.4895, 103.7450, 'Johor Bahru',  'Johor',     'JHR-UMB-01', 800)
on conflict do nothing;

insert into public.river_gauges
  (station_code, station_name, river, district, state, lat, lon, normal_m, alert_m, warning_m, danger_m)
values
  ('JPS-SKU-01', 'Skudai River Station', 'Sungai Skudai', 'Skudai', 'Johor', 1.5340, 103.6600, 0.9, 1.5, 2.2, 2.8),
  ('JPS-KLG-01', 'Klang River Station', 'Sungai Klang', 'Shah Alam', 'Selangor', 3.0730, 101.5180, 2.0, 3.0, 3.8, 4.5),
  ('JPS-MUR-01', 'Muar River Station', 'Sungai Muar', 'Muar', 'Johor', 2.0500, 102.5700, 1.2, 2.0, 2.8, 3.5)
on conflict (station_code) do nothing;

insert into public.river_readings (gauge_id, recorded_at, level_m)
select g.id, r.recorded_at, r.level_m
from (values
  ('JPS-SKU-01', '2026-12-07T00:00:00Z'::timestamptz, 0.90),
  ('JPS-SKU-01', '2026-12-07T02:00:00Z'::timestamptz, 0.95),
  ('JPS-SKU-01', '2026-12-07T04:00:00Z'::timestamptz, 1.02),
  ('JPS-SKU-01', '2026-12-07T06:00:00Z'::timestamptz, 1.15),
  ('JPS-SKU-01', '2026-12-07T08:00:00Z'::timestamptz, 1.30),
  ('JPS-SKU-01', '2026-12-07T10:00:00Z'::timestamptz, 1.48),
  ('JPS-SKU-01', '2026-12-07T12:00:00Z'::timestamptz, 1.65),
  ('JPS-SKU-01', '2026-12-07T14:00:00Z'::timestamptz, 1.80),
  ('JPS-SKU-01', '2026-12-07T16:00:00Z'::timestamptz, 1.95),
  ('JPS-SKU-01', '2026-12-07T18:00:00Z'::timestamptz, 2.15),
  ('JPS-SKU-01', '2026-12-07T20:00:00Z'::timestamptz, 2.35),
  ('JPS-SKU-01', '2026-12-07T22:00:00Z'::timestamptz, 2.55),
  ('JPS-KLG-01', '2026-12-07T00:00:00Z'::timestamptz, 2.40),
  ('JPS-KLG-01', '2026-12-07T02:00:00Z'::timestamptz, 2.45),
  ('JPS-KLG-01', '2026-12-07T04:00:00Z'::timestamptz, 2.50),
  ('JPS-KLG-01', '2026-12-07T06:00:00Z'::timestamptz, 2.55),
  ('JPS-KLG-01', '2026-12-07T08:00:00Z'::timestamptz, 2.60),
  ('JPS-KLG-01', '2026-12-07T10:00:00Z'::timestamptz, 2.65),
  ('JPS-KLG-01', '2026-12-07T12:00:00Z'::timestamptz, 2.70),
  ('JPS-KLG-01', '2026-12-07T14:00:00Z'::timestamptz, 2.75),
  ('JPS-KLG-01', '2026-12-07T16:00:00Z'::timestamptz, 2.80),
  ('JPS-KLG-01', '2026-12-07T18:00:00Z'::timestamptz, 2.90),
  ('JPS-KLG-01', '2026-12-07T20:00:00Z'::timestamptz, 3.00),
  ('JPS-KLG-01', '2026-12-07T22:00:00Z'::timestamptz, 3.05),
  ('JPS-MUR-01', '2026-12-07T00:00:00Z'::timestamptz, 1.10),
  ('JPS-MUR-01', '2026-12-07T02:00:00Z'::timestamptz, 1.12),
  ('JPS-MUR-01', '2026-12-07T04:00:00Z'::timestamptz, 1.15),
  ('JPS-MUR-01', '2026-12-07T06:00:00Z'::timestamptz, 1.18),
  ('JPS-MUR-01', '2026-12-07T08:00:00Z'::timestamptz, 1.16),
  ('JPS-MUR-01', '2026-12-07T10:00:00Z'::timestamptz, 1.14),
  ('JPS-MUR-01', '2026-12-07T12:00:00Z'::timestamptz, 1.12),
  ('JPS-MUR-01', '2026-12-07T14:00:00Z'::timestamptz, 1.10),
  ('JPS-MUR-01', '2026-12-07T16:00:00Z'::timestamptz, 1.08),
  ('JPS-MUR-01', '2026-12-07T18:00:00Z'::timestamptz, 1.07),
  ('JPS-MUR-01', '2026-12-07T20:00:00Z'::timestamptz, 1.06),
  ('JPS-MUR-01', '2026-12-07T22:00:00Z'::timestamptz, 1.05)
) as r(station_code, recorded_at, level_m)
join public.river_gauges g on g.station_code = r.station_code
on conflict do nothing;

insert into public.state_flood_status (state, status, message, updated_at) values
  ('Johor', 'warning', 'Sungai Skudai has exceeded the warning level at Skudai station. Avoid low-lying areas and riverbanks in Johor Bahru and Skudai.', '2026-12-07T22:00:00Z'),
  ('Selangor', 'watch', 'Sungai Klang approaching alert level. Monitor updates if travelling through Shah Alam and Klang.', '2026-12-07T22:00:00Z'),
  ('Putrajaya', 'normal', 'No flood warnings in effect.', '2026-12-07T22:00:00Z'),
  ('Pahang', 'normal', 'No flood warnings in effect.', '2026-12-07T22:00:00Z'),
  ('Perak', 'normal', 'No flood warnings in effect.', '2026-12-07T22:00:00Z')
on conflict (state) do nothing;
