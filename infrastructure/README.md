# infrastructure

Terraform for the cloud environment on Google Cloud. See [cloud environment](../docs/cloud.md) and [ADR 0008](../docs/adr/0008-gke-zonal-cluster-with-spot-nodes.md).

- [bootstrap](bootstrap): the foundation, applied once by hand with local state and never destroyed by the session teardown. It creates the budget alert, the state bucket, Workload Identity Federation for GitHub Actions and the `terraform-plan` service account. Copy [terraform.tfvars.example](bootstrap/terraform.tfvars.example) to `terraform.tfvars` before the first apply.
- [cluster](cluster): the session cluster: a VPC, a node service account, a zonal GKE Standard cluster and one Spot node pool. `scripts/cloud-up.sh` creates it and `scripts/cloud-down.sh` destroys it. Its state is in the state bucket, under the prefix `cluster`. The bucket is passed at init time, so it is not in the repo.

The [terraform workflow](../.github/workflows/terraform.yml) checks formatting and validates every configuration here. On pull requests it also plans `cluster` with the read-only `terraform-plan` service account, once the repository secrets are set. See [cloud environment](../docs/cloud.md#ci).
