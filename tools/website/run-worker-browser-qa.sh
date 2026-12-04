#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
worker="$root/backend/waitlist-worker"
wrangler="$worker/node_modules/.bin/wrangler"
if [[ ! -x "$wrangler" ]]; then
  printf 'Install the locked Worker dependencies with npm ci first.\n' >&2
  exit 1
fi
if lsof -nP -iTCP:8787 -iTCP:8788 -sTCP:LISTEN >/dev/null 2>&1; then
  printf 'Browser QA requires loopback ports 8787 and 8788.\n' >&2
  exit 1
fi

umask 077
qa_dir=$(mktemp -d /tmp/dishcrave-browser-worker-XXXXXX)
export WEBSITE_QA_WORKER_PERSIST="$qa_dir/d1"
export WEBSITE_QA_WORKER_ENV_FILE="$qa_dir/local.env"
export WEBSITE_QA_WORKER_ORIGIN='http://127.0.0.1:8787'
export WEBSITE_QA_OUT="$qa_dir/browser"
printf 'Browser QA evidence: %s\n' "$qa_dir"

{
  printf 'TURNSTILE_SECRET_KEY=1x0000000000000000000000000000000AA\n'
  printf 'TOKEN_SIGNING_SECRET=%s\n' "$(openssl rand -hex 32)"
  printf 'RATE_LIMIT_SECRET=%s\n' "$(openssl rand -hex 32)"
} > "$WEBSITE_QA_WORKER_ENV_FILE"

cd "$worker"
"$wrangler" d1 migrations apply DB --local --persist-to "$WEBSITE_QA_WORKER_PERSIST" > "$qa_dir/migrations.log" 2>&1
"$wrangler" dev --local --ip 127.0.0.1 --port 8787 \
  --env-file "$WEBSITE_QA_WORKER_ENV_FILE" --persist-to "$WEBSITE_QA_WORKER_PERSIST" > "$qa_dir/worker.log" 2>&1 &
worker_pid=$!
trap 'kill "$worker_pid" 2>/dev/null || true; wait "$worker_pid" 2>/dev/null || true' EXIT

for attempt in {1..30}; do
  if curl -fsS --max-time 2 "$WEBSITE_QA_WORKER_ORIGIN/health" >/dev/null 2>&1; then
    break
  fi
  kill -0 "$worker_pid"
  sleep 1
done
curl -fsS --max-time 2 "$WEBSITE_QA_WORKER_ORIGIN/health" >/dev/null
if [[ "${1:-}" == "--preview" ]]; then
  node "$root/tools/website/local-worker-preview.mjs"
else
  node "$root/tools/website/browser-qa.cjs"
fi
