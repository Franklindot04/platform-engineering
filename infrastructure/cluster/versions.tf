terraform {
  required_version = ">= 1.17.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
  }

  # Partial configuration: the bucket is passed at init time with
  # -backend-config="bucket=...". It is the state_bucket output of infrastructure/bootstrap.
  backend "gcs" {
    prefix = "cluster"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
