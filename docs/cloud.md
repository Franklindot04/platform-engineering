# Cloud environment

The cloud environment runs the full profile from [ADR 0007](adr/0007-cluster-profiles.md) on GKE. The decision for GKE, a zonal cluster and Spot nodes is in [ADR 0008](adr/0008-gke-zonal-cluster-with-spot-nodes.md).

Issue #11 builds it in two parts. The first part, the foundation, exists today. The cluster is planned in the second part.

## What the foundation creates

[infrastructure/bootstrap](../infrastructure/bootstrap) is applied once, by hand, with local state. The session teardown never destroys it.

| Resource | Purpose |
| --- | --- |
| Project services | Enables the APIs for budgets, resource manager, service usage, storage, compute, GKE, IAM, IAM credentials and security token service. Destroying the configuration leaves them on |
| Budget `platform-engineering sessions` | Budget alert for this project only. Alerts at 50%, 90% and 100% of current spend and at 100% of forecasted spend. The budget counts usage before credits, so the alerts fire while credits are being used. Emails go to the billing account admins and users |
| Bucket `<project_id>-tfstate` | Terraform state for the cluster configuration. Versioning on, the last 10 noncurrent versions kept, uniform bucket-level access, public access prevention enforced |
| Workload identity pool `github` with provider `github-actions` | Lets GitHub Actions exchange its OIDC token for a short-lived Google token. Accepts tokens from the repository in `github_repository` only |
| Service account `terraform-plan` | Identity for `terraform plan` in CI: `roles/viewer` on the project, `roles/storage.objectAdmin` on the state bucket only. Only workflows of `github_repository` can use it |

No service account key is created. CI gets short-lived tokens through Workload Identity Federation.

### Why the budget comes first

Every cluster is created for a session and destroyed after it. A cluster that is not destroyed keeps costing money. The budget is in the foundation, so the alert exists before the first billable resource. A budget alert sends emails. It does not stop spending.

## One-time setup

You need the gcloud CLI, Terraform 1.17 or later and the GitHub CLI. You need permission to create a project and to link it to a billing account, and to create budgets on that billing account.

1. Sign in. The second command stores credentials for Terraform.

   ```bash
   gcloud auth login
   ```

   ```bash
   gcloud auth application-default login
   ```

2. Create a project and link it to the billing account. Use your own project ID and billing account ID.

   ```bash
   gcloud projects create <project-id>
   ```

   ```bash
   gcloud billing projects link <project-id> --billing-account <billing-account-id>
   ```

3. Enable the APIs that Terraform calls before it can enable the others. The provider sends every call with the project as the quota project, so these must be on first.

   ```bash
   gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com billingbudgets.googleapis.com --project <project-id>
   ```

4. Copy the example variables and fill them in. `terraform.tfvars` is git-ignored.

   ```bash
   cp infrastructure/bootstrap/terraform.tfvars.example infrastructure/bootstrap/terraform.tfvars
   ```

   | Variable | Value |
   | --- | --- |
   | `project_id` | The project from step 2 |
   | `billing_account` | The billing account ID |
   | `budget_amount` | The monthly budget, in whole units of the currency |
   | `budget_currency` | The currency code of the billing account |
   | `region` | Default `europe-west1` |
   | `github_repository` | Default `Franklindot04/platform-engineering`. Change it for a fork |

5. Apply the foundation. Read the plan before you confirm.

   ```bash
   terraform -chdir=infrastructure/bootstrap init
   ```

   ```bash
   terraform -chdir=infrastructure/bootstrap apply
   ```

## GitHub repository variables

The workflows that plan the cluster (planned in the second part) read three repository variables. They are not secrets: they name resources, but grant nothing on their own. Set them from the Terraform outputs. Each value is piped into `gh variable set`, so it is not printed. Run the commands from the repo root.

```bash
terraform -chdir=infrastructure/bootstrap output -raw workload_identity_provider | gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER
```

```bash
terraform -chdir=infrastructure/bootstrap output -raw plan_service_account | gh variable set GCP_PLAN_SERVICE_ACCOUNT
```

```bash
terraform -chdir=infrastructure/bootstrap output -raw state_bucket | gh variable set GCP_STATE_BUCKET
```

## Bootstrap state

The state of `infrastructure/bootstrap` is local, in `infrastructure/bootstrap/terraform.tfstate`. It is git-ignored. Keep it: it is the only record Terraform has of the foundation. Without it, a later apply tries to create the budget, the bucket and the identity resources again and fails on the ones that already exist.

The state holds the billing account ID and the budget amount. Do not commit it or share it.

## CI

The [terraform workflow](../.github/workflows/terraform.yml) runs on pull requests and on `main` when `infrastructure` or the workflow changes. It checks formatting with `terraform fmt -check -recursive infrastructure`, then runs `terraform init -backend=false` and `terraform validate` in every directory under `infrastructure` that has `.tf` files. It has no cloud credentials.

## Planned: second part

- Terraform for the zonal GKE Standard cluster with one Spot node pool, with its state in the state bucket.
- A workflow that runs `terraform plan` with the `terraform-plan` service account through Workload Identity Federation.
- Session scripts that create the cluster, bootstrap Argo CD with the full profile and destroy the cluster after the session.
- The platform's metrics-server application on kind only, because GKE ships its own.
