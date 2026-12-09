# Cloud environment

The cloud environment runs the full profile from [ADR 0007](adr/0007-cluster-profiles.md) on GKE. The decision for GKE, a zonal cluster and Spot nodes is in [ADR 0008](adr/0008-gke-zonal-cluster-with-spot-nodes.md).

It has two parts:

- The foundation in [infrastructure/bootstrap](https://github.com/Franklindot04/platform-engineering/tree/main/infrastructure/bootstrap), applied once.
- The session cluster in [infrastructure/cluster](https://github.com/Franklindot04/platform-engineering/tree/main/infrastructure/cluster), created at the start of every session and destroyed at the end.

## What the foundation creates

[infrastructure/bootstrap](https://github.com/Franklindot04/platform-engineering/tree/main/infrastructure/bootstrap) is applied once, by hand, with local state. The session teardown never destroys it.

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

## GitHub repository secrets

The plan job in the [terraform workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/terraform.yml) reads four repository secrets. The values grant nothing on their own, but they name the project and its resources. As secrets, the runner masks them in the log from the first line, including in the `env` and `with` blocks it prints for each step.

Set them from the Terraform outputs and the gcloud config. `gh secret set` reads each value from stdin, so it is not printed. Run the commands from the repo root.

```bash
terraform -chdir=infrastructure/bootstrap output -raw workload_identity_provider | gh secret set GCP_WORKLOAD_IDENTITY_PROVIDER
```

```bash
terraform -chdir=infrastructure/bootstrap output -raw plan_service_account | gh secret set GCP_PLAN_SERVICE_ACCOUNT
```

```bash
terraform -chdir=infrastructure/bootstrap output -raw state_bucket | gh secret set GCP_STATE_BUCKET
```

```bash
gcloud config get-value project 2>/dev/null | tr -d '\n' | gh secret set GCP_PROJECT_ID
```

## Bootstrap state

The state of `infrastructure/bootstrap` is local, in `infrastructure/bootstrap/terraform.tfstate`. It is git-ignored. Keep it: it is the only record Terraform has of the foundation. Without it, a later apply tries to create the budget, the bucket and the identity resources again and fails on the ones that already exist.

The state holds the billing account ID and the budget amount. Do not commit it or share it.

## What the session cluster creates

[infrastructure/cluster](https://github.com/Franklindot04/platform-engineering/tree/main/infrastructure/cluster) keeps its state in the state bucket under the prefix `cluster`. The bucket is passed at init time with `-backend-config`, so its name is not in the repo.

| Resource | Purpose |
| --- | --- |
| VPC `platform` with subnetwork `platform-nodes` | Private ranges for nodes, pods and services, and private Google access. No firewall rule in this configuration allows ingress from outside the VPC |
| Service account `platform-nodes` | Node identity with `roles/container.defaultNodeServiceAccount` only, the minimum GKE documents for node service accounts |
| GKE Standard cluster `platform` | Zonal, in `europe-west1-b`, release channel REGULAR, VPC-native, Workload Identity. The control plane is reached only through the DNS-based endpoint. The IP-based endpoint, the HTTP load balancing add-on, managed Prometheus and GKE's Gateway API are off. Logging and monitoring collect system components only |
| Node pool `spot` | One Spot node, `e2-standard-4`, 50 GB `pd-balanced` disk, label `ingress-ready=true`, metadata server `GKE_METADATA`, shielded node with secure boot |

## Sessions

You need the gcloud CLI with `gke-gcloud-auth-plugin`, Terraform, kubectl and helm, and the foundation applied. Sign in with `gcloud auth login` and `gcloud auth application-default login`, and set the project once with `gcloud config set project <project-id>`.

The session scripts read the project from `gcloud config get-value project` and the state bucket from `terraform -chdir=infrastructure/bootstrap output -raw state_bucket`. They do not print either. Anything they print, errors included, goes through a mask that replaces the project, the bucket, numbers of 10 or more digits and email addresses.

1. Create the cluster. The script runs `terraform apply`, gets credentials through the DNS-based endpoint, names the kube context `gke-platform` (it replaces an existing one), waits until the node is Ready and prints the node count and the Kubernetes version.

   ```bash
   scripts/cloud-up.sh
   ```

2. Install Argo CD with the full profile. See [Argo CD](argocd.md#context).

   ```bash
   scripts/argocd-bootstrap.sh --context gke-platform --profile full
   ```

3. Reach the Gateway. Traefik has no public load balancer. Forward a local port to the `websecure` port of the `traefik` Service, on 127.0.0.1 only:

   ```bash
   kubectl port-forward svc/traefik -n traefik --address 127.0.0.1 8443:443 --context gke-platform
   ```

   In a second terminal, save the CA certificate of the cluster and call the hello service:

   ```bash
   kubectl get secret local-ca -n cert-manager --context gke-platform -o jsonpath='{.data.ca\.crt}' | base64 -d > /tmp/platform-gke-ca.crt
   ```

   ```bash
   curl --cacert /tmp/platform-gke-ca.crt --resolve hello.platform.test:8443:127.0.0.1 https://hello.platform.test:8443
   ```

4. Run the checks from #9 in [observability](observability.md), with `--context gke-platform` in place of `--context kind-platform`:
   - Grafana opens and the **Services** dashboard shows `hello`.
   - Traces of `hello` show in Tempo and its logs show in Loki, with the link between them.
   - Prometheus lists the three alert rules.

5. Destroy the cluster. Do this at the end of every session.

   ```bash
   scripts/cloud-down.sh
   ```

   The script runs `terraform destroy` in `infrastructure/cluster` only, never in `infrastructure/bootstrap`. It deletes the kube context `gke-platform`, then counts what is left in the project and prints each count:

   - GKE clusters
   - compute instances
   - disks
   - static addresses
   - forwarding rules

   Every count must be 0. If any count is not 0, or a step fails, the script exits 1. Check the project in the console before you end the session.

Spot nodes can be reclaimed at any time. If the node goes away, GKE creates a new one when capacity is available. Pods on it restart, and data in `emptyDir` volumes is lost.

## CI

The [terraform workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/terraform.yml) runs on pull requests and on `main` when `infrastructure` or the workflow changes.

The `validate` job checks formatting with `terraform fmt -check -recursive infrastructure`, then runs `terraform init -backend=false` and `terraform validate` in every directory under `infrastructure` that has `.tf` files. It has no cloud credentials.

The `plan` job runs on pull requests only, after `validate`. A job-level condition cannot read secrets, so the job sets `HAS_CLOUD` from whether `GCP_WORKLOAD_IDENTITY_PROVIDER` is set, and every step checks it. Without the secrets, the steps are skipped. With them, the job signs in as `terraform-plan` through Workload Identity Federation and runs `terraform plan -lock=false` in `infrastructure/cluster`. It does not change anything and does not take the state lock.

How the plan job keeps the project out of the log:

- The four values are repository secrets, so the runner shows them as `***` from the first line.
- The project number is part of the provider name but is not a secret of its own. The first step derives it and registers it with `::add-mask::`.
- The auth step gets the project ID from `GCP_PROJECT_ID`, and Terraform gets it as `TF_VAR_project_id`.
- The plan is written to a file on the runner. The log shows only the resource lines that start with `  # ` and the `Plan:` line. On an error it shows the error lines, which are masked too.
- The plan file is not uploaded.
