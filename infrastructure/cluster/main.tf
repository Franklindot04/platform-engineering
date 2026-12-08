# The session cluster. Created by scripts/cloud-up.sh and destroyed by scripts/cloud-down.sh.
# See docs/cloud.md and docs/adr/0008-gke-zonal-cluster-with-spot-nodes.md.

# Network. A custom VPC has no rule that allows ingress, and this configuration adds none.
resource "google_compute_network" "platform" {
  name                    = var.cluster_name
  auto_create_subnetworks = false
}

# Private ranges for nodes, pods and services. They are not reachable from outside the VPC.
resource "google_compute_subnetwork" "nodes" {
  name                     = "${var.cluster_name}-nodes"
  region                   = var.region
  network                  = google_compute_network.platform.id
  ip_cidr_range            = "10.10.0.0/24"
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.20.0.0/16"
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.30.0.0/20"
  }
}

# Node identity with the minimum role GKE documents for node service accounts.
resource "google_service_account" "nodes" {
  account_id   = "${var.cluster_name}-nodes"
  display_name = "GKE nodes of ${var.cluster_name}"
}

resource "google_project_iam_member" "nodes" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = google_service_account.nodes.member
}

resource "google_container_cluster" "platform" {
  name     = var.cluster_name
  location = var.zone

  # The default pool is replaced by the Spot pool below.
  remove_default_node_pool = true
  initial_node_count       = 1

  # The cluster is destroyed after every session.
  deletion_protection = false

  network         = google_compute_network.platform.id
  subnetwork      = google_compute_subnetwork.nodes.id
  networking_mode = "VPC_NATIVE"

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  release_channel {
    channel = "REGULAR"
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # The control plane is reached only through the DNS-based endpoint, with Google sign-in.
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }
    ip_endpoints_config {
      enabled = false
    }
  }

  enable_shielded_nodes = true

  addons_config {
    # No load balancers from Ingress resources. Traefik is reached with port-forward.
    http_load_balancing {
      disabled = true
    }
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
    managed_prometheus {
      enabled = false
    }
  }

  # No gateway_api_config: GKE's Gateway API stays off. The platform installs its own CRDs.

  depends_on = [google_project_iam_member.nodes]
}

resource "google_container_node_pool" "spot" {
  name       = "spot"
  location   = var.zone
  cluster    = google_container_cluster.platform.name
  node_count = 1

  node_config {
    spot         = true
    machine_type = var.machine_type
    disk_size_gb = var.disk_size_gb
    disk_type    = "pd-balanced"

    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]

    # Traefik runs on nodes with this label, as on kind.
    labels = {
      "ingress-ready" = "true"
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
