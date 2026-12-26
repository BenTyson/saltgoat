#!/usr/bin/env bash
# Builds a throwaway Postgres from supabase/migrations and checks the access
# rules in rls.sql. Touches nothing outside a temporary folder.
#
#   supabase/tests/run.sh
#
# Needs the Postgres 15+ server binaries (initdb, pg_ctl, psql) on PATH or in PG_BIN.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
source "$here/db.sh"

build_db
psql < "$here/rls.sql"
