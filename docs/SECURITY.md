# Security

## Who uses it

The public, signed out or with a free or Pro account, and one admin (Ben). No live launch yet.

## What would hurt most

1. Where a person climbs and when, notes on private profiles, and email addresses leaking.
2. Someone deleting or changing other people's summits, photos or posts.
3. Wrong route or closure facts reaching a climber.
4. Pro given away, or a paying person not getting it.

## Who we defend against

- Any signed-in person calling the database directly with the public key and their own token. This is the main one: **row level security is the boundary, not the app.** `npm run test:db` proves it.
- Strangers forging webhook calls, which could grant Pro or send email.
- Spam and scraping by bots.

We don't defend against a stolen Supabase, Railway or GitHub login beyond keeping secrets out of the repo.

## How it works

- The Supabase URL and anon key are public by design. The service role key skips every rule and is only for server jobs and webhooks.
- There is one admin, known by user id in `src/lib/server/admin.ts` and in the database's `is_admin()`. The id isn't a secret.
- Webhooks compare a shared secret with `safeSecretEqual()`. Stripe checks its own signature.
- Forum Markdown is cleaned with DOMPurify before it is shown as HTML.
- `/api/v1/` allows any origin on purpose. It uses tokens, not cookies.

## Reporting a weakness

This repository is public. Don't describe an open hole in a doc, commit message, pull request or code comment. Tell Ben in the project instead, and write it up here only once the fix is live.
