#!/usr/bin/env bash
# Install Argo CD on the local cluster and apply the root application.
# Usage: scripts/argocd-bootstrap.sh [branch], where branch defaults to main.

set -euo pipefail

branch="${1:-main}"
context="kind-platform"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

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

helm upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version 10.20.4 \
  --namespace argocd \
  --create-namespace \
  --values "$root/platform/argocd/values.yaml" \
  --kube-context "$context" \
  --wait \
  --timeout 5m

# The second expression sets the branch that root patches into its child applications.
sed -e "s|targetRevision: main\$|targetRevision: \"$branch\"|" -e "s|value: main\$|value: \"$branch\"|" \
  "$root/gitops/root-app.yaml" | kubectl apply --context "$context" -f -

kubectl get applications -n argocd --context "$context"
