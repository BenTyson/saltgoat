# Manual Actions Required

## Database

- [x] Run `supabase db push` to apply the `20250308000000_add_subscriptions.sql` migration
- [x] Run `supabase gen types typescript --project-id seywnbufuewbiwoouwkk > src/lib/types/database.ts` to regenerate types

## Stripe Setup

- [x] Create a Stripe account at stripe.com (or use existing)
- [x] Get test API keys from Stripe Dashboard > Developers > API keys
- [x] Create a Stripe Product: "SaltGoat Pro" with a recurring Price of $29.99/year
- [x] Configure the Stripe Customer Portal (Dashboard > Settings > Billing > Customer portal)
  - Enable cancellation, plan changes if desired
  - Add SaltGoat branding
- [x] Set up a Stripe webhook endpoint pointing to `https://saltgoat.co/api/webhooks/stripe`
  - Events to listen for: `checkout.session.completed`, `customer.subscription.updated`, `customer.subscription.deleted`, `invoice.payment_failed`

## Environment Variables

Set these in Railway (and locally in `.env` for dev):

- [x] `STRIPE_SECRET_KEY` -- from Stripe Dashboard (use test key `sk_test_...` first)
- [x] `STRIPE_WEBHOOK_SECRET` -- from the webhook endpoint config (`whsec_...`)
- [x] `PUBLIC_STRIPE_PRICE_ID` -- the Price ID for $29.99/yr (`price_...`)

## Code Changes After Stripe Setup

- [x] `npm install stripe` in the project
- [x] Replace stub functions in `src/lib/server/stripe.ts` with real Stripe SDK calls
- [x] Uncomment Supabase import in `src/routes/api/webhooks/stripe/+server.ts`

## RevenueCat Setup (Mobile IAP)

- [x] Create account at revenuecat.com
- [x] Create project "SaltGoat"
- [x] Add iOS app: bundle ID `com.saltgoat.app`, App Store Connect API key linked
- [ ] Add Android app: package `com.saltgoat.app`, upload Google service account JSON
- [x] Create entitlement: `SaltGoat Pro` (code constant: `PRO_ENTITLEMENT = 'SaltGoat Pro'`)
- [x] Create product mapping: `saltgoat_pro_annual` (App Store) + `yearly` (Test Store)
- [x] Create offering: `default` with annual package linked to the product
- [x] Configure webhook: URL `https://saltgoat.co/api/webhooks/revenuecat`, Authorization header `Bearer <REVENUECAT_WEBHOOK_SECRET>`
- [x] Copy iOS API key (`appl_...`) to `mobile/.env`
- [ ] Copy Android API key (`goog_...`) to `mobile/.env` when Android app is added
- [x] Run `supabase db push` to apply `20260331000000_add_revenuecat_columns.sql`
- [x] Set `REVENUECAT_WEBHOOK_SECRET` in Railway env vars
- [ ] Test purchase flow on physical device with sandbox tester account

### App Store Connect (subscription product)

- [x] App Store Connect > My Apps > SaltGoat > Subscriptions
- [x] Create subscription group: "SaltGoat Pro"
- [x] Create subscription product: $29.99/year, product ID `saltgoat_pro_annual`
- [x] Add localized display name and description
- [x] App Store Connect API key created and linked to RevenueCat

### Google Play Console (subscription product)

- [ ] Google Play Console > SaltGoat > Monetize > Products > Subscriptions
- [ ] Create subscription matching the iOS product
- [ ] Create base plan (annual, $29.99)

## Google Search Console

- [ ] Go to https://search.google.com/search-console
- [ ] Add property: `https://saltgoat.co`
- [ ] Verify via DNS TXT record (recommended) or HTML file upload
- [ ] Submit sitemap: `https://saltgoat.co/sitemap.xml`
- [ ] Request indexing for key pages: `/`, `/peaks`, `/learn`, `/blog`

## Weather Webhook

The weather data pipeline runs at `POST /api/webhooks/weather`.

- [x] `WEBHOOK_SECRET` set in Railway env vars
- [ ] Set up the scheduled job in Railway. It needs no code, just curl:
  1. In the SaltGoat project: **New → Docker Image**, image `curlimages/curl`, name it `weather-cron`.
  2. **Variables:** add `WEBHOOK_SECRET` as a reference to the web service's value.
  3. **Settings → Start Command:** `sh -c 'curl --fail-with-body --silent --show-error --max-time 600 -X POST -H "x-webhook-secret: $WEBHOOK_SECRET" https://saltgoat.co/api/webhooks/weather'`
  4. **Settings → Cron Schedule:** `0 0,6,12,18 * * *` (UTC). **Restart Policy:** Never.
  5. Run it once by hand and check that https://saltgoat.co/health/weather says `"ok":true`.
- [ ] Point an uptime monitor at `https://saltgoat.co/health/weather`. It answers 503 when forecasts are more than 13 hours old, so it also catches a job that never runs. A run that fails emails hello@saltgoat.co by itself.
- [ ] Upgrade to Open-Meteo commercial API key (~10 EUR/month) — required for commercial use with paid subscriptions

## 3D Route Viewer (MapTiler)

- [x] Sign up at [maptiler.com](https://www.maptiler.com/) and get a free API key
- [x] Set `PUBLIC_MAPTILER_API_KEY` in `.env` (local) and Railway env vars
- [x] Set `EXPO_PUBLIC_MAPTILER_API_KEY` in `mobile/.env` (same key)
- [x] ~~Test GPX imported for Quandary Peak - East Ridge (synthetic, 57 points)~~ Removed from the live site: it was a made-up line
- [ ] Source real GPX files from CalTopo for priority routes (see `docs/gpx-import-guide.md`)
- [ ] Run `node scripts/import-gpx.mjs data/gpx/` to populate `routes.trail_geometry` for remaining routes
- [ ] Upgrade to MapTiler paid plan if traffic exceeds 100K tiles/month free tier

## Other

- [x] ~~Plausible~~ Umami analytics configured (self-hosted on Railway)
