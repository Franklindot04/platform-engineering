variable "project_id" {
  description = "ID of the Google Cloud project that holds the platform."
  type        = string
}

variable "billing_account" {
  description = "ID of the billing account linked to the project. Used for the budget."
  type        = string
  sensitive   = true
}

variable "budget_amount" {
  description = "Monthly budget for the project, in whole units of budget_currency."
  type        = number
  sensitive   = true
}

variable "budget_currency" {
  description = "Currency code of the budget. Must match the currency of the billing account."
  type        = string
}

variable "region" {
  description = "Region for the state bucket and, later, the cluster."
  type        = string
  default     = "europe-west1"
}

variable "github_repository" {
  description = "GitHub repository, as owner/name, whose workflows may use the plan service account."
  type        = string
  default     = "Franklindot04/platform-engineering"
}
