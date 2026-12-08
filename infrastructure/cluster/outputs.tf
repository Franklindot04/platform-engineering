output "cluster_name" {
  description = "Name of the GKE cluster."
  value       = google_container_cluster.platform.name
}

output "zone" {
  description = "Zone of the GKE cluster."
  value       = google_container_cluster.platform.location
}
