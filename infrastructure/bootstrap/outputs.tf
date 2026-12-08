# Set these as GitHub repository variables. See docs/cloud.md.

output "workload_identity_provider" {
  description = "Full resource name of the Workload Identity Federation provider for GitHub Actions."
  value       = google_iam_workload_identity_pool_provider.github_actions.name
}

output "plan_service_account" {
  description = "Email of the service account that CI uses for terraform plan."
  value       = google_service_account.terraform_plan.email
}

output "state_bucket" {
  description = "Name of the bucket for Terraform state."
  value       = google_storage_bucket.tfstate.name
}
