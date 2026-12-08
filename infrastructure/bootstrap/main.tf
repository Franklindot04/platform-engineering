# The foundation for the cloud environment. Applied once by hand, with local state.
# The session teardown never destroys it. See docs/cloud.md.

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  services = toset([
    "billingbudgets",
    "cloudresourcemanager",
    "serviceusage",
    "storage",
    "compute",
    "container",
    "iam",
    "iamcredentials",
    "sts",
  ])
}

resource "google_project_service" "this" {
  for_each = local.services

  project            = var.project_id
  service            = "${each.key}.googleapis.com"
  disable_on_destroy = false
}

# Budget alert for this project only. Created before any billable resource.
# No all_updates_rule: email notifications go to the billing account admins and users,
# the default recipients. The block would need a Pub/Sub topic or a monitoring channel.
resource "google_billing_budget" "sessions" {
  billing_account = var.billing_account
  display_name    = "platform-engineering sessions"

  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
    # Count usage before credits, so the alerts fire while credits are being used.
    credit_types_treatment = "EXCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = var.budget_currency
      units         = tostring(floor(var.budget_amount))
    }
  }

  threshold_rules {
    threshold_percent = 0.5
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 0.9
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  depends_on = [google_project_service.this]
}

# Remote state for the cluster configuration in the second part of #11.
resource "google_storage_bucket" "tfstate" {
  name          = "${var.project_id}-tfstate"
  location      = var.region
  force_destroy = false

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  # Keep the last 10 noncurrent versions. The live version counts as a newer version,
  # so a noncurrent version is deleted once it has 11 newer versions.
  lifecycle_rule {
    condition {
      num_newer_versions = 11
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [google_project_service.this]
}

# Workload Identity Federation: GitHub Actions exchanges its OIDC token for a short-lived token.
resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github"
  display_name              = "GitHub"
  description               = "GitHub Actions workflows of the platform repository."

  depends_on = [google_project_service.this]
}

resource "google_iam_workload_identity_pool_provider" "github_actions" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-actions"
  display_name                       = "GitHub Actions"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  # Only tokens from this repository are accepted.
  attribute_condition = "assertion.repository == \"${var.github_repository}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# Read-only identity for Terraform plans in CI.
resource "google_service_account" "terraform_plan" {
  account_id   = "terraform-plan"
  display_name = "Terraform plan"
  description  = "Used by GitHub Actions to run terraform plan. Read access only, plus the state bucket."

  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "terraform_plan_viewer" {
  project = var.project_id
  role    = "roles/viewer"
  member  = google_service_account.terraform_plan.member
}

resource "google_storage_bucket_iam_member" "terraform_plan_state" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectAdmin"
  member = google_service_account.terraform_plan.member
}

resource "google_service_account_iam_member" "terraform_plan_github" {
  service_account_id = google_service_account.terraform_plan.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}
