-- Made-up people and posts for the sandbox. Never run this on a real database.

-- PostgREST passes the token as JSON; the test stub reads the older setting.
create or replace function auth.uid() returns uuid language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
  )::uuid
$$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('a0000000-0000-4000-8000-000000000001', 'climber@example.com', '{"full_name":"Sandbox Climber"}'),
  ('a0000000-0000-4000-8000-000000000002', 'other@example.com', '{"full_name":"Other Climber"}'),
  -- The app and the access rules know the admin by this id.
  ('c983d602-d0e0-4da6-be9d-f91a456bfdb0', 'admin@example.com', '{"full_name":"Sandbox Admin"}');

insert into user_summits (user_id, peak_id, date_summited, conditions, notes)
  select 'a0000000-0000-4000-8000-000000000001', id, current_date - 90, 'Bluebird', 'Sandbox summit note'
  from peaks where slug in ('quandary-peak', 'mt-bierstadt', 'grays-peak');

insert into user_reviews (user_id, peak_id, rating, title, body)
  select 'a0000000-0000-4000-8000-000000000002', id, 4, 'Sandbox review', 'Goats at the false summit, wind on top.'
  from peaks where slug = 'quandary-peak';

insert into trail_reports (user_id, peak_id, hike_date, trail_status, crowd_level, road_status, notes)
  select 'a0000000-0000-4000-8000-000000000002', id, current_date - 2, 'mixed', 'light', 'open', 'Sandbox trail report'
  from peaks where slug = 'quandary-peak';

insert into forum_topics (slug, title, body, category_id, author_id)
  select 'sandbox-topic', 'Sandbox topic: when do you start?', 'I aim to be off the summit before noon. You?',
    id, 'a0000000-0000-4000-8000-000000000002'
  from forum_categories where slug = 'general';

insert into peak_forecasts (peak_id, elevation_band, elevation_ft, forecast_date, time_period,
    temperature_f, feels_like_f, humidity_percent, wind_speed_mph, wind_gust_mph, wind_direction,
    cloud_cover_percent, weather_code, visibility_miles, freezing_level_ft)
  select p.id, b.band, p.elevation - b.below, current_date + d, t.period,
    30 + b.below / 300 + t.warmer, 20 + b.below / 300 + t.warmer, 50, 15 + d, 25 + d, 270,
    20 + d * 10, case when d % 3 = 2 then 71 else 1 end, 10, 11000
  from peaks p
  cross join (values ('summit', 0), ('mid', 2000), ('base', 4000)) b(band, below)
  cross join (values ('morning', 0), ('afternoon', 10), ('night', -8)) t(period, warmer)
  cross join generate_series(0, 6) d;
