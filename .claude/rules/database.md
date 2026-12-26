---
paths:
  - "supabase/**"
  - "packages/shared/src/types/**"
---

# Database

- Never edit a migration that is on `main`: the live database won't run it again. Add a new one with a later timestamp than every other file.
- Every table needs row level security, and every rule needs a check in `supabase/tests/rls.sql`. People can call the database directly with their own token, so a rule that lives only in the app doesn't count.
- `SECURITY DEFINER` functions must set `search_path`. The tests fail without it.
- No secrets in migrations. Read them from Supabase Vault, as `notify_user_signup()` does.
- Changing a peak or route fact: put its source in a comment in the migration.
- Migrations alone can't rebuild the database: ten peaks exist only in `seed.sql`. `supabase/tests/db.sh` handles that.
- After Ben applies a migration, regenerate the types into the shared package, not into `src/lib/types/`:
  `supabase gen types typescript --project-id seywnbufuewbiwoouwkk 2>/dev/null > packages/shared/src/types/database.ts`
  From the cloud, edit that file by hand to match the migration.
