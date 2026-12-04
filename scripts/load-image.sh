#!/usr/bin/env bash
# Build the image for services/<name>, load it into the kind cluster and
# restart the deployment if it exists.
# Usage: scripts/load-image.sh <name>

set -euo pipefail

cluster="platform"
context="kind-platform"
namespace="apps"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -ne 1 ]]; then
  echo "usage: scripts/load-image.sh <name>" >&2
  exit 1
fi

name="$1"

if [[ ${#name} -gt 63 || ! "$name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
  echo "error: $name is not a lowercase DNS label" >&2
  exit 1
fi

dir="$root/services/$name"
if [[ ! -f "$dir/Dockerfile" ]]; then
  echo "error: services/$name/Dockerfile not found" >&2
  exit 1
fi

for tool in docker kind; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: $tool is not on PATH, see docs/local-setup.md" >&2
    exit 1
  fi
done

if ! docker info >/dev/null 2>&1; then
  echo "error: docker is not running" >&2
  exit 1
fi

clusters="$(kind get clusters 2>/dev/null)"
if ! grep -Fqx "$cluster" <<<"$clusters"; then
  echo "error: no kind cluster named $cluster, run scripts/cluster-up.sh first" >&2
  exit 1
fi

version="$(git -C "$root" rev-parse --short HEAD)"
image="$name:dev"

docker build --tag "$image" --build-arg VERSION="$version" "$dir"
kind load docker-image "$image" --name "$cluster"

if command -v kubectl >/dev/null 2>&1 &&
  kubectl get deployment "$name" -n "$namespace" --context "$context" >/dev/null 2>&1; then
  kubectl rollout restart deployment "$name" -n "$namespace" --context "$context"
  kubectl rollout status deployment "$name" -n "$namespace" --context "$context" --timeout=120s
else
  echo "loaded $image; no deployment $name in namespace $namespace, so nothing to restart"
fi
