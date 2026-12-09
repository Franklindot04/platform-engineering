# platform-engineering

A platform for teams that gives them service templates, self-service infrastructure, GitOps deployment, cluster policies, signed images and observability. It runs on a local kind cluster first, with a GKE cluster on Google Cloud for the full profile. The code is in the [GitHub repository](https://github.com/Franklindot04/platform-engineering).

## How the docs are organised

- Walkthrough: from an empty laptop to a running, signed and monitored service, in stage order. Start with the [walkthrough](walkthrough.md).
- Guides: how to set up, run and change each part of the platform, in reading order.
- Architecture: diagrams of the clusters and the path of a change, on the [architecture](architecture.md) page.
- Runbooks: symptoms, causes, checks and fixes for known problems, listed in [runbooks](runbooks/README.md).
- Decision records: why each larger choice was made, and what it rules out.

## Guides

1. [Local setup](local-setup.md): create the kind cluster.
2. [Argo CD](argocd.md): bootstrap Argo CD and the cluster profiles.
3. [Add-ons](addons.md): what Argo CD installs.
4. [Cluster policies](policies.md): the Kyverno admission rules.
5. [Image supply chain](supply-chain.md): how CI builds, scans, signs and publishes images.
6. [Service templates](templates.md): create, build and deploy a service.
7. [Observability](observability.md): metrics, logs, traces, dashboards and alerts.
8. [Cloud environment](cloud.md): the GKE cluster and its sessions.
9. [Developer portal](portal.md): the catalog and the service template in Backstage.
10. [Docs site](docs-site.md): how this site is built and published.

## Decision records

The [decision records](adr/README.md) list every decision with its status.
