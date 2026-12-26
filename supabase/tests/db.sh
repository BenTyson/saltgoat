# Shared by run.sh and scripts/sandbox/start.sh: builds a throwaway Postgres
# from supabase/migrations. Source it, then call `build_db [listen address] [port]`.
# Sets $work (the temporary folder) and `psql` (connected to the new database).
#
# Needs the Postgres 15+ server binaries (initdb, pg_ctl, psql) on PATH or in PG_BIN.
supabase_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PG_BIN="${PG_BIN:-$(dirname "$(command -v initdb || ls -d /usr/lib/postgresql/*/bin/initdb 2>/dev/null | tail -1)")}"

# Postgres refuses to run as root.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }

stop_db() {
  as_pg "$PG_BIN/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1 || true
  rm -rf "$work"
}

psql() { "$PG_BIN/psql" -h "$work" -p "$db_port" -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 "$@"; }

build_db() {
  local listen="${1:-}"
  db_port="${2:-5432}"
  work="$(as_pg mktemp -d)"
  trap stop_db EXIT

  as_pg "$PG_BIN/initdb" -D "$work/data" -U postgres -A trust >/dev/null
  as_pg "$PG_BIN/pg_ctl" -D "$work/data" -w -l "$work/log" \
    -o "-c listen_addresses='$listen' -p $db_port -k $work" start >/dev/null
  chmod 755 "$work"

  psql < "$supabase_dir/tests/stub.sql"
  local file
  for file in "$supabase_dir"/migrations/*.sql; do
    # Ten peaks exist only in seed.sql, and this migration needs them.
    if [[ "$file" == *20241227440000_add_alternate_routes.sql ]]; then psql < "$supabase_dir/seed.sql" >/dev/null; fi
    if ! psql --single-transaction < "$file" >/dev/null 2>"$work/err"; then
      echo "Migration failed: $(basename "$file")"; cat "$work/err"; exit 1
    fi
  done
  echo "All migrations applied."
}
