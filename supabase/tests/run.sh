#!/usr/bin/env bash
# Builds a throwaway Postgres from supabase/migrations and checks the access
# rules in rls.sql. Touches nothing outside a temporary folder.
#
#   supabase/tests/run.sh
#
# Needs the Postgres 15+ server binaries (initdb, pg_ctl, psql) on PATH or in PG_BIN.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
migrations="$here/../migrations"
PG_BIN="${PG_BIN:-$(dirname "$(command -v initdb || ls -d /usr/lib/postgresql/*/bin/initdb 2>/dev/null | tail -1)")}"

# Postgres refuses to run as root.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }

work="$(as_pg mktemp -d)"
trap 'as_pg "$PG_BIN/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

as_pg "$PG_BIN/initdb" -D "$work/data" -U postgres -A trust >/dev/null
as_pg "$PG_BIN/pg_ctl" -D "$work/data" -w -l "$work/log" -o "-c listen_addresses='' -k $work" start >/dev/null

psql() { "$PG_BIN/psql" -h "$work" -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 "$@"; }

chmod 755 "$work"
psql < "$here/stub.sql"
for file in "$migrations"/*.sql; do
  # Ten peaks exist only in seed.sql, and this migration needs them.
  if [[ "$file" == *20241227440000_add_alternate_routes.sql ]]; then psql < "$here/../seed.sql" >/dev/null; fi
  if ! psql --single-transaction < "$file" >/dev/null 2>"$work/err"; then
    echo "Migration failed: $(basename "$file")"; cat "$work/err"; exit 1
  fi
done
echo "All migrations applied."
psql < "$here/rls.sql"
