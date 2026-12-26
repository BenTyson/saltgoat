#!/usr/bin/env bash
# Runs the web app at http://localhost:4466 against a throwaway local database,
# so a change can be checked in a browser without keys and without touching the
# live project. Everything is deleted on exit.
#
#   npm run sandbox
#
# Needs Linux, Docker (for PostgREST) and the Postgres 15+ server binaries.
# Sign in with climber@example.com, other@example.com or admin@example.com,
# password "sandbox".
#
# Stand-ins, not the real thing: sign-in is a small fake (see gateway.mjs), and
# photo storage, email, payments and Google sign-in are off.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$here/../.."
source "$root/supabase/tests/db.sh"

for port in 4466 54321 54322 54323; do
  if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    echo "Port $port is in use. Is another sandbox or 'npm run dev' running?"; exit 1
  fi
done

docker_log=/tmp/sandbox-dockerd.log
if ! docker info >/dev/null 2>&1; then
  # Cloud containers have Docker installed but not started.
  if [ "$(id -u)" != 0 ]; then echo "Start Docker first."; exit 1; fi
  nohup dockerd >"$docker_log" 2>&1 &
  for _ in $(seq 30); do docker info >/dev/null 2>&1 && break; sleep 1; done
  docker info >/dev/null 2>&1 || { echo "Docker did not start, see $docker_log"; exit 1; }
fi

build_db 127.0.0.1 54322
psql < "$here/seed.sql"

# Signs tokens for this throwaway database only.
export SANDBOX_JWT_SECRET="saltgoat-sandbox-only-not-a-real-secret"
eval "$(node "$here/gateway.mjs" --print-keys)"

container="saltgoat-sandbox-$$"
cleanup() {
  kill ${gateway_pid:-} ${vite_pid:-} 2>/dev/null || true
  docker rm -f "$container" >/dev/null 2>&1 || true
  stop_db
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker run -d --name "$container" --network host \
  -e PGRST_DB_URI="postgres://postgres@127.0.0.1:54322/postgres" \
  -e PGRST_DB_SCHEMAS=public -e PGRST_DB_ANON_ROLE=anon -e PGRST_DB_MAX_ROWS=1000 \
  -e PGRST_JWT_SECRET="$SANDBOX_JWT_SECRET" \
  -e PGRST_SERVER_HOST=127.0.0.1 -e PGRST_SERVER_PORT=54323 \
  postgrest/postgrest:v13.0.5 >/dev/null

PSQL="$PG_BIN/psql" node "$here/gateway.mjs" &
gateway_pid=$!

# Set here, these win over a local .env, so the sandbox can't reach live services.
export PUBLIC_SUPABASE_URL=http://127.0.0.1:54321
export PUBLIC_SUPABASE_ANON_KEY="$SANDBOX_ANON_KEY"
export SUPABASE_SERVICE_ROLE_KEY="$SANDBOX_SERVICE_KEY"
export PUBLIC_MAPTILER_API_KEY= STRIPE_SECRET_KEY= STRIPE_PRICE_ID= STRIPE_WEBHOOK_SECRET=
export SPARROW_URL= SPARROW_API_KEY= SENTRY_DSN=
export WEBHOOK_SECRET=sandbox SUPABASE_WEBHOOK_SECRET=sandbox REVENUECAT_WEBHOOK_SECRET=sandbox

cd "$root"
node node_modules/vite/bin/vite.js dev &
vite_pid=$!
wait "$vite_pid"
