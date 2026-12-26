import type { RequestHandler } from './$types';
import { json } from '@sveltejs/kit';
import { forecastAgeHours, FORECAST_STALE_HOURS } from '$lib/utils/weather';

// For an uptime monitor. Answers 503 when forecasts are missing or old, which
// also catches the case where the scheduled job never ran at all.
export const GET: RequestHandler = async ({ locals }) => {
  const { data, error } = await locals.supabase
    .from('peak_forecasts')
    .select('fetched_at')
    .not('fetched_at', 'is', null)
    .order('fetched_at', { ascending: false })
    .limit(1)
    .maybeSingle();

  const lastUpdate = data?.fetched_at ?? null;
  const ok = !error && lastUpdate !== null && forecastAgeHours(lastUpdate) < FORECAST_STALE_HOURS;

  return json(
    { ok, lastUpdate },
    { status: ok ? 200 : 503, headers: { 'Cache-Control': 'no-store' } }
  );
};
