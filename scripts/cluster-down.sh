#!/usr/bin/env bash
# Delete the local kind cluster named platform, if it exists.

set -euo pipefail

cluster="platform"

clusters="$(kind get clusters)"
if grep -Fqx "$cluster" <<<"$clusters"; then
  kind delete cluster --name "$cluster"
else
  echo "nothing to delete: no kind cluster named $cluster"
fi
