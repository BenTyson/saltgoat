---
name: verify
description: Check a web change by running SaltGoat on a throwaway database and using it in a real browser. Use before calling any change to pages, forms, sign-in, the API or the database done.
---

# Verify a change

1. Start the sandbox in the background: `npm run sandbox`. It is ready when `curl -sf localhost:4466/health` answers, usually within 20 seconds. It builds the database from your working tree, so restart it after changing a migration.
2. Write a throwaway Playwright script outside the repo and do what a climber would do. Sign in at `/auth` as `climber@example.com`, `other@example.com` or `admin@example.com`, password `sandbox`. Wait for `networkidle` before typing, or the page may not be listening yet.
3. Reload after saving, to prove the change was stored.
4. Then try to break it: signed out, as the other climber, empty and very long input, a double click, a phone-size window, dark mode.
5. Look at your screenshots. Compare visual work with `docs/DESIGN.md`.
6. Stop the sandbox. Report what you did, what you saw and what you couldn't check.

Seeded data: Quandary Peak has a review, a trail report and a summit by the climber, `/community/general/sandbox-topic` exists, and every peak has a made-up 7-day forecast.

The sandbox can't show photo uploads, email, payments, Google sign-in or 3D maps, and map tiles are blocked in the cloud. Its sign-in is a small fake, so changes to sign-in itself also need a check on the real site.

If something here is wrong or missing, fix this file in the same pull request.
