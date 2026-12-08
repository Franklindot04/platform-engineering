#!/usr/bin/env bash
# Create the session cluster from infrastructure/cluster and set the kube context gke-platform.
# Usage: scripts/cloud-up.sh
# Needs the foundation from infrastructure/bootstrap. See docs/cloud.md#sessions.

set -euo pipefail

# The shared part below is the same in cloud-up.sh and cloud-down.sh.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cluster_dir="$root/infrastructure/cluster"
bootstrap_dir="$root/infrastructure/bootstrap"
context="gke-platform"
project=""
bucket=""

# Replace the project, the state bucket, numbers of 10 or more digits and email addresses.
# Reads stdin, writes stdout.
mask() {
  local args=(-E -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/<email>/g')
  if [[ -n "$bucket" ]]; then
    args+=(-e "s/${bucket//./\\.}/<state-bucket>/g")
  fi
  if [[ -n "$project" ]]; then
    args+=(-e "s/${project}/<project>/g")
  fi
  args+=(-e 's/[0-9]{10,}/<number>/g')
  sed "${args[@]}"
}

fail() {
  echo "error: $*" | mask >&2
  exit 1
}

require_tools() {
  local tool
  for tool in "$@"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      fail "$tool is not on PATH, see docs/cloud.md"
    fi
  done
}

# Read the project and the state bucket. Neither is printed.
read_project_and_bucket() {
  project="$(gcloud config get-value project 2>/dev/null || true)"
  if [[ -z "$project" || "$project" == "(unset)" ]]; then
    project=""
    fail "no gcloud project is set, run gcloud config set project first"
  fi
  if [[ ! "$project" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]]; then
    project=""
    fail "the gcloud project is not a valid project ID"
  fi

  if ! bucket="$(terraform -chdir="$bootstrap_dir" output -raw state_bucket 2>/dev/null)" || [[ -z "$bucket" ]]; then
    bucket=""
    fail "no state_bucket output in infrastructure/bootstrap, apply it first, see docs/cloud.md"
  fi
}

# Run a command with its output captured. On failure print the masked output and return its status.
run_quiet() {
  local out status=0
  out="$("$@" 2>&1)" || status=$?
  if [[ $status -ne 0 ]]; then
    mask <<<"$out" >&2
  fi
  return "$status"
}

terraform_init() {
  run_quiet terraform -chdir="$cluster_dir" init -input=false -no-color -reconfigure \
    -backend-config="bucket=$bucket" ||
    fail "terraform init failed in infrastructure/cluster"
}

require_tools gcloud terraform kubectl gke-gcloud-auth-plugin
read_project_and_bucket

echo "initializing infrastructure/cluster"
terraform_init

echo "applying infrastructure/cluster"
status=0
out="$(terraform -chdir="$cluster_dir" apply -auto-approve -input=false -no-color \
  -var "project_id=$project" 2>&1)" || status=$?
if [[ $status -ne 0 ]]; then
  mask <<<"$out" >&2
  fail "terraform apply failed, run scripts/cloud-down.sh to remove what was created"
fi
grep -E '^Apply complete' <<<"$out" | mask

cluster_name="$(terraform -chdir="$cluster_dir" output -raw cluster_name)"
zone="$(terraform -chdir="$cluster_dir" output -raw zone)"

echo "getting credentials through the DNS-based endpoint"
run_quiet gcloud container clusters get-credentials "$cluster_name" \
  --zone "$zone" --project "$project" --dns-endpoint ||
  fail "gcloud container clusters get-credentials failed"

# gcloud names the context gke_<project>_<zone>_<cluster>. Replace any existing gke-platform context.
if kubectl config get-contexts "$context" >/dev/null 2>&1; then
  run_quiet kubectl config delete-context "$context" || fail "could not delete the old context $context"
fi
run_quiet kubectl config rename-context "gke_${project}_${zone}_${cluster_name}" "$context" ||
  fail "could not rename the context to $context"
echo "kube context: $context"

echo "waiting for the node to be Ready"
for _ in $(seq 1 60); do
  if [[ -n "$(kubectl get nodes --context "$context" -o name 2>/dev/null)" ]]; then
    break
  fi
  sleep 5
done
run_quiet kubectl wait --for=condition=Ready nodes --all --context "$context" --timeout 10m ||
  fail "the node did not become Ready"

nodes="$(kubectl get nodes --context "$context" -o name | wc -l | tr -d ' ')"
version="$(kubectl get --raw /version --context "$context" | sed -nE 's/.*"gitVersion": *"([^"]+)".*/\1/p')"
echo "nodes: $nodes"
echo "kubernetes version: $version"
echo "next: scripts/argocd-bootstrap.sh --context $context --profile full"
