# infrastructure

Terraform for the cloud environment on Google Cloud. See [cloud environment](../docs/cloud.md) and [ADR 0008](../docs/adr/0008-gke-zonal-cluster-with-spot-nodes.md).

- [bootstrap](bootstrap): the foundation, applied once by hand with local state and never destroyed by the session teardown. It creates the budget alert, the state bucket, Workload Identity Federation for GitHub Actions and the `terraform-plan` service account. Copy [terraform.tfvars.example](bootstrap/terraform.tfvars.example) to `terraform.tfvars` before the first apply.
- The cluster configuration is planned in the second part of #11.

The [terraform workflow](../.github/workflows/terraform.yml) checks formatting and validates every configuration here on pull requests. It has no cloud credentials.
