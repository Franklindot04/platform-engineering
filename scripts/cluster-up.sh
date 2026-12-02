#!/usr/bin/env bash
# Create the local kind cluster named platform, if it does not exist, and print its nodes.

set -euo pipefail

cluster="platform"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for tool in kind kubectl docker; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: $tool is not on PATH, see docs/local-setup.md" >&2
    exit 1
  fi
done

if ! docker info >/dev/null 2>&1; then
  echo "error: docker info failed, start Docker and try again" >&2
  exit 1
fi

clusters="$(kind get clusters)"
if grep -Fqx "$cluster" <<<"$clusters"; then
  echo "kind cluster $cluster already exists"
  exit 0
fi

kind create cluster --config "$root/platform/kind-config.yaml" --wait 120s
kubectl get nodes --context "kind-$cluster"
