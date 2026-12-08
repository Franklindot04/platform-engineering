# 0008: GKE zonal cluster with Spot nodes

## Status

Accepted

## Context

The full profile from [ADR 0007](0007-cluster-profiles.md) needs more memory than the local single-node kind cluster has. The observability stack is checked on a cloud cluster instead, as planned in [local cluster first](0001-local-cluster-first.md).

The cloud cluster is used in short sessions. Every cluster is destroyed after the session, so cost depends on how long a cluster runs and on fees that are charged per cluster.

CI needs read access to the cloud project for Terraform plans. Long-lived keys in GitHub secrets can leak and must be rotated by hand.

## Decision

Use GKE Standard:

- One zonal cluster in `europe-west1`, with one Spot node pool of a single `e2-standard-4` node.
- The cluster is created at the start of a session and destroyed after it. The project, the state bucket and the identity setup stay.
- A budget alert on the project is created first, before any billable resource. The budget counts usage before credits, so the alerts fire while credits are being used.
- CI authenticates with Workload Identity Federation. GitHub's OIDC token is exchanged for a short-lived token of a service account. No key is stored.
- The control plane is reached through its DNS-based endpoint with Google sign-in, so no IP allowlist is kept.
- Traefik stays inside the cluster and is reached with `kubectl port-forward`, so no public load balancer is created.

Options compared, from the public pricing pages "Google Kubernetes Engine pricing", "Azure Kubernetes Service pricing" and "Amazon EKS pricing":

- AKS: the Free tier has no control-plane fee.
- EKS: a control-plane fee per cluster per hour.
- GKE: the free tier covers the cluster management fee of one zonal cluster per billing account. Spot VMs are charged at a lower rate than standard VMs.

## Consequences

- Spot nodes can be reclaimed at any time. This is acceptable for test sessions: the session is run again.
- GKE ships its own metrics-server. The platform's metrics-server application will run on kind only (planned in the second part of #11).
- One zone and one node: no high availability.
- The budget alert notifies. It does not stop spending.
- Nothing is reachable from the internet. Every UI is opened with a port-forward.
