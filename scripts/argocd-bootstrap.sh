#!/usr/bin/env bash
# Install Argo CD on the local cluster and apply the root application.
# Usage: scripts/argocd-bootstrap.sh [--profile core|full] [branch]
# The profile defaults to core and the branch to main. See docs/argocd.md#profiles.

set -euo pipefail

usage() {
  echo "usage: $0 [--profile core|full] [branch]" >&2
  exit 1
}

profile="core"
branch=""
context="kind-platform"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile)
      [[ $# -ge 2 ]] || usage
      profile="$2"
      shift 2
      ;;
    --profile=*)
      profile="${1#--profile=}"
      shift
      ;;
    -h | --help)
      usage
      ;;
    -*)
      echo "error: unknown option $1" >&2
      usage
      ;;
    *)
      [[ -z "$branch" ]] || usage
      branch="$1"
      shift
      ;;
  esac
done

branch="${branch:-main}"

case "$profile" in
  core | full) ;;
  *)
    echo "error: profile must be core or full, not $profile" >&2
    exit 1
    ;;
esac

if [[ ! "$branch" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]]; then
  echo "error: branch name $branch has unsupported characters" >&2
  exit 1
fi

for tool in kubectl helm; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: $tool is not on PATH, see docs/local-setup.md" >&2
    exit 1
  fi
done

if ! kubectl config get-contexts "$context" >/dev/null 2>&1; then
  echo "error: kube context $context does not exist, run scripts/cluster-up.sh first" >&2
  exit 1
fi

echo "profile: $profile, branch: $branch"

helm upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version 10.20.4 \
  --namespace argocd \
  --create-namespace \
  --values "$root/platform/argocd/values.yaml" \
  --kube-context "$context" \
  --wait \
  --timeout 5m

# Apply a root application with the branch set. The second expression sets the branch
# that the root application patches into its child applications.
apply_root() {
  sed -e "s|targetRevision: main\$|targetRevision: \"$branch\"|" -e "s|value: main\$|value: \"$branch\"|" \
    "$root/gitops/$1" | kubectl apply --context "$context" -f -
}

apply_root root-app.yaml

if [[ "$profile" == "full" ]]; then
  apply_root root-full-app.yaml

  # observability-config creates the ConfigMap in the last sync wave of root-full.
  echo "waiting for ConfigMap telemetry in namespace apps"
  kubectl wait --for=create configmap/telemetry -n apps --context "$context" --timeout 15m

  # Services read the collector address only when the container starts.
  deployments="$(kubectl get deployments -n apps --context "$context" -o name)"
  if [[ -n "$deployments" ]]; then
    # Word splitting is intended: one argument per deployment.
    # shellcheck disable=SC2086
    kubectl rollout restart -n apps --context "$context" $deployments
  else
    echo "no deployments in namespace apps to restart"
  fi
elif kubectl get application root-full -n argocd --context "$context" >/dev/null 2>&1; then
  echo "note: root-full from the full profile exists. The core profile does not remove it, see docs/argocd.md#profiles."
fi

kubectl get applications -n argocd --context "$context"
