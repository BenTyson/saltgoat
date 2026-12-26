---
paths:
  - "src/**"
---

# Web app

- Sign-in: in loads and form actions use `locals.supabase` and `await locals.safeGetSession()`. In `/api/v1/` use `requireAuth(request)`. Never trust `auth.getSession()` alone, and don't create another server client: parallel ones race on token refresh.
- Business logic goes in `src/lib/server/`, in functions that take the Supabase client first, so pages and `/api/v1/` share it. Endpoints stay thin.
- Check all input on the server, in the form action and in the endpoint. The database's CHECK constraints are the backstop.
- `src/lib/data`, `src/lib/utils` and `src/lib/types` mostly re-export `@saltgoat/shared`. Edit the original in `packages/shared/src/`, and list a new file in that package's `exports`.
- New public forms and anything that creates content need `rateLimit()`.
- Build JSON-LD with `jsonLdScript()` and escape text in email HTML with `escapeHtml()`, both in `src/lib/utils/html.ts`.
- Svelte 5 runes only in new code. Some older components still use `class:` directives.
- `src/lib/server/supabase.ts` also has a service client that skips every access rule. It is for webhooks and jobs, never for a person's request.
