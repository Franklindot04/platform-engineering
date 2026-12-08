terraform {
  required_version = ">= 1.17.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region

  # The budgets API needs a quota project. Send API calls with this project as the quota project.
  user_project_override = true
  billing_project       = var.project_id
}
