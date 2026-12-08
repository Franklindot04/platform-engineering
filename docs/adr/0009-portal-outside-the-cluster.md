# 0009: Portal outside the cluster

## Status

Accepted

## Context

Stage 10 adds a developer portal: a Backstage app with the catalog of the platform and a template that creates a new service as a pull request. It could run on a developer's machine or as a deployment in the cluster.

The portal is used next to the code: to see what the platform runs, where each part lives in the repo, and to start a new service. The clusters are short-lived. The kind cluster is created and deleted by hand, and the GKE cluster exists for one session at a time, see [cloud environment](../cloud.md#sessions).

Inside the cluster, the portal would need:

- its own image, built, scanned and signed by the pipeline in [supply chain](../supply-chain.md), because namespaces with the platform label accept only signed images from GitHub Container Registry
- a database, because the default in-memory SQLite loses everything on restart and does not work with more than one replica
- real sign-in, because the guest provider is meant for local use only
- a route through the Gateway, a TLS name and the GitHub token as a Secret

## Decision

Run the portal locally, outside the cluster:

- `scripts/portal-start.sh` starts the backend on port 7007 and, once it answers, the app on port 3000.
- The catalog is read from files in the repo, starting at `catalog/all.yaml`, into an in-memory database.
- Sign-in is the guest provider, mapped to the user `guest` in group `platform`.
- The GitHub token is in `portal/.env`, written by `scripts/portal-token.sh` and ignored by git.

## Consequences

- No image, database, sign-in setup or Secret to run. The portal works without a cluster.
- Every developer runs their own portal. There is no shared view, and nothing is kept between restarts.
- The catalog reflects the files of the checked-out branch, not what is deployed.
- The portal does not show live cluster state. The Kubernetes plugin is installed but not configured.

To run it inside a cluster later:

1. Build the backend image with `yarn build-image` in CI, scan and sign it, and add it to the images workflow.
2. Add PostgreSQL and point `app-config.production.yaml` at it.
3. Replace guest sign-in with GitHub sign-in and a resolver that maps GitHub users to catalog users.
4. Read the catalog from GitHub with `url` locations instead of `file` locations.
5. Add an Application, an HTTPRoute such as `portal.platform.test`, and the GitHub token as a Secret.
