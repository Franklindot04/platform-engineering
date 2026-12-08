#!/usr/bin/env bash
# Ask for a GitHub token and write it to portal/.env as GITHUB_TOKEN, readable by the owner only.
# The portal uses it to read the repository and to open pull requests from the template.
# Usage: scripts/portal-token.sh

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$root/portal/.env"

if [[ $# -ne 0 ]]; then
  echo "usage: scripts/portal-token.sh" >&2
  exit 1
fi

# -s keeps the token off the screen.
read -rsp "GitHub token: " token
echo

if [[ -z "$token" ]]; then
  echo "error: the token is empty, portal/.env was not changed" >&2
  exit 1
fi

# Create the file with mode 600 before the token goes in.
umask 077
: >"$env_file"
chmod 600 "$env_file"
printf 'GITHUB_TOKEN=%s\n' "$token" >"$env_file"
unset token

echo "wrote GITHUB_TOKEN to portal/.env (mode 600)"
