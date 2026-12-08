variable "project_id" {
  description = "ID of the Google Cloud project that holds the platform."
  type        = string
}

variable "region" {
  description = "Region of the network."
  type        = string
  default     = "europe-west1"
}

variable "zone" {
  description = "Zone of the cluster and its node."
  type        = string
  default     = "europe-west1-b"
}

variable "cluster_name" {
  description = "Name of the GKE cluster. Also the prefix of the network and the node service account."
  type        = string
  default     = "platform"
}

variable "machine_type" {
  description = "Machine type of the Spot node."
  type        = string
  default     = "e2-standard-4"
}

variable "disk_size_gb" {
  description = "Boot disk size of the node, in GB."
  type        = number
  default     = 50
}
