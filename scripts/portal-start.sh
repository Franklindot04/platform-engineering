#!/usr/bin/env bash
# Start the developer portal locally: the app on port 3000 and the backend on port 7007.
# Loads portal/.env if it exists, see scripts/portal-token.sh.
# Usage: scripts/portal-start.sh

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
portal="$root/portal"
env_file="$portal/.env"

if [[ $# -ne 0 ]]; then
  echo "usage: scripts/portal-start.sh" >&2
  exit 1
fi

if ! command -v yarn >/dev/null 2>&1; then
  echo "error: yarn is not on PATH, run corepack enable, see docs/portal.md" >&2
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

cd "$portal"
exec yarn start
