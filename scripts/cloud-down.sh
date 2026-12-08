#!/usr/bin/env bash
# Destroy the session cluster from infrastructure/cluster and check that nothing billable is left.
# Usage: scripts/cloud-down.sh
# Never touches infrastructure/bootstrap. See docs/cloud.md#sessions.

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

require_tools gcloud terraform kubectl
read_project_and_bucket

result=0

echo "initializing infrastructure/cluster"
terraform_init

echo "destroying infrastructure/cluster"
status=0
out="$(terraform -chdir="$cluster_dir" destroy -auto-approve -input=false -no-color \
  -var "project_id=$project" 2>&1)" || status=$?
if [[ $status -ne 0 ]]; then
  mask <<<"$out" >&2
  echo "error: terraform destroy failed, the checklist below shows what is left" >&2
  result=1
else
  grep -E '^Destroy complete' <<<"$out" | mask
fi

# Remove the context and the cluster and user entries it points to.
if kubectl config get-contexts "$context" >/dev/null 2>&1; then
  kube_cluster="$(kubectl config view -o jsonpath="{.contexts[?(@.name==\"$context\")].context.cluster}")"
  kube_user="$(kubectl config view -o jsonpath="{.contexts[?(@.name==\"$context\")].context.user}")"
  run_quiet kubectl config delete-context "$context" || result=1
  if [[ -n "$kube_cluster" ]]; then
    run_quiet kubectl config delete-cluster "$kube_cluster" || true
  fi
  if [[ -n "$kube_user" ]]; then
    run_quiet kubectl config unset "users.$kube_user" || true
  fi
  echo "deleted kube context $context"
else
  echo "no kube context $context"
fi

# Count what is left in the project. Every count must be 0.
count() {
  local out status=0
  out="$("$@" --project "$project" --format="value(name)" 2>&1)" || status=$?
  if [[ $status -ne 0 ]]; then
    mask <<<"$out" >&2
    echo "unknown"
    return
  fi
  grep -c . <<<"$out" || true
}

echo "left in the project:"
checks=(
  "GKE clusters|gcloud container clusters list"
  "compute instances|gcloud compute instances list"
  "disks|gcloud compute disks list"
  "static addresses|gcloud compute addresses list"
  "forwarding rules|gcloud compute forwarding-rules list"
)
for check in "${checks[@]}"; do
  label="${check%%|*}"
  read -r -a command <<<"${check#*|}"
  n="$(count "${command[@]}")"
  echo "  $label: $n"
  if [[ "$n" != "0" ]]; then
    result=1
  fi
done

if [[ $result -ne 0 ]]; then
  echo "error: resources are left or a step failed, check the project before you end the session" >&2
fi
exit "$result"
