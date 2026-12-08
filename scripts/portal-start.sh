#!/usr/bin/env bash
# Start the developer portal locally: the backend on port 7007 first, then the app on port 3000
# once the backend answers. Starting both at once can make the backend's dev startup time out.
# Loads portal/.env if it exists, see scripts/portal-token.sh.
# Usage: scripts/portal-start.sh

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
portal="$root/portal"
env_file="$portal/.env"
readiness_url="http://127.0.0.1:7007/.backstage/health/v1/readiness"
wait_seconds=120

if [[ $# -ne 0 ]]; then
  echo "usage: scripts/portal-start.sh" >&2
  exit 1
fi

for tool in yarn curl pgrep; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: $tool is not on PATH, see docs/portal.md" >&2
    exit 1
  fi
done

if curl -fsS -o /dev/null --max-time 2 "$readiness_url" 2>/dev/null; then
  echo "error: a backend already answers on port 7007, stop it first" >&2
  exit 1
fi

if [[ -f "$env_file" ]]; then
  # Export every variable in the file without printing it.
  set -a
  # shellcheck source=/dev/null
  source "$env_file"
  set +a
  echo "loaded portal/.env"
else
  echo "portal/.env not found: the portal starts, but the scaffolder cannot open pull requests." >&2
  echo "Run scripts/portal-token.sh to add a GitHub token." >&2
fi

backend_pid=""

# Send a signal to a process and all its children, children first.
# shellcheck disable=SC2329 # called from stop_backend, which the EXIT trap runs
signal_tree() {
  local signal="$1" pid="$2" child
  for child in $(pgrep -P "$pid" || true); do
    signal_tree "$signal" "$child"
  done
  kill "-$signal" "$pid" 2>/dev/null || true
}

# Stop the backend and its children, so nothing keeps listening on port 7007.
# shellcheck disable=SC2329 # run by the EXIT trap
stop_backend() {
  if [[ -z "$backend_pid" ]] || ! kill -0 "$backend_pid" 2>/dev/null; then
    return
  fi
  echo "stopping the backend"
  signal_tree TERM "$backend_pid"
  for _ in {1..10}; do
    if ! kill -0 "$backend_pid" 2>/dev/null; then
      break
    fi
    sleep 1
  done
  signal_tree KILL "$backend_pid"
  wait "$backend_pid" 2>/dev/null || true
  backend_pid=""
}

trap stop_backend EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cd "$portal"

echo "starting the backend on port 7007"
yarn workspace backend start &
backend_pid=$!

echo "waiting up to $wait_seconds seconds for $readiness_url"
ready=false
for ((i = 0; i < wait_seconds; i++)); do
  if ! kill -0 "$backend_pid" 2>/dev/null; then
    echo "error: the backend exited before it was ready" >&2
    exit 1
  fi
  if curl -fsS -o /dev/null --max-time 2 "$readiness_url" 2>/dev/null; then
    ready=true
    break
  fi
  sleep 1
done

if [[ "$ready" != true ]]; then
  echo "error: the backend did not answer on $readiness_url within $wait_seconds seconds" >&2
  exit 1
fi

echo "the backend is ready, starting the app on port 3000"
status=0
yarn workspace app start || status=$?
exit "$status"
