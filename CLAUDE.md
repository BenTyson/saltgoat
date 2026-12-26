# SaltGoat

A site and app for climbing Colorado's 14ers. SvelteKit web app in `src/`, Expo app in `mobile/`, code both use in `packages/shared/`, Supabase for the database and sign-in, Railway for hosting. Solo project, owned by Ben. Not launched yet.

Read these when the work touches them. Update one in the same pull request when a decision in it changes.

- `docs/PRODUCT.md`: who it's for, what makes it win, what's still undecided
- `docs/DESIGN.md`: the design bar and where the redesign stands
- `docs/SECURITY.md`: what we protect and from whom
- `docs/ben.md`: setup only Ben can do, in dashboards and stores

## Check your work

| Command | Use |
| --- | --- |
| `npm run build` | Must pass. Without a `.env`, set `PUBLIC_SUPABASE_URL`, `PUBLIC_SUPABASE_ANON_KEY` and `PUBLIC_MAPTILER_API_KEY` to any value |
| `npm run check` | Types. 29 errors were there on 2026-12-26: add none, and fix the ones in files you touch |
| `npm run test:db` | Any change under `supabase/`. Rebuilds the database and tests who can read and write what |
| `npm run sandbox` | The web app on a throwaway local database, no keys needed. The `verify` skill says how to use it |
| `cd mobile && npx tsc --noEmit` | Any change under `mobile/` or `packages/shared/`. `npx expo export --platform ios --output-dir /tmp/expo` also proves the app still bundles |

- Before calling a web change done, use it in a real browser with the `verify` skill, and say what you saw. A passing build is not proof.
- `npm run lint` already fails across the repo. Don't reformat files you aren't changing.

## What the code won't tell you

- **This repository is public.** Keep secrets, open security holes and business plans out of code, docs, commits and pull requests.
- **Live services:** `npm run dev` with Ben's `.env` talks to the live database. Every push to `main` deploys the site through Railway. Migrations don't run with it: only Ben applies them (`supabase db push`). So merged code must also work on the database as it was before the migration, and the pull request says what Ben has to run.
- **Climbers rely on the facts.** Never invent or estimate a trailhead, distance, elevation, closure or trail line. Name the source, and leave a value empty when you can't confirm one.
- **Data licensing:** Forest Service trails and USGS elevation are public domain. COTREX, 14ers.com GPX files and Lists of John need permission first. Open-Meteo's free tier is non-commercial.
- **The mobile app has never been in a store**, so `/api/v1/` has no old clients to protect yet. Until it ships, change both sides together.
- **Forecasts** are written by a scheduled POST to `/api/webhooks/weather`. `/health/weather` answers 503 when they are missing or old.
- **12 routes have no trailhead position on purpose:** nobody could confirm one. Before adding one, check it against the ground elevation, and check that the route's gain is at least the climb from trailhead to summit.
- `peak_conditions` is the old weather table, still written beside `peak_forecasts`. Build on `peak_forecasts`.
- The "58 peaks" count is hardcoded in many places. 13ers come later, so don't add more of them.
- `docs/audit/` is a July 2026 snapshot. Recheck anything in it against the code.
