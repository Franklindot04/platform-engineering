# 0007: Cluster profiles

## Status

Accepted

## Context

Stage 9 adds an observability stack: Prometheus with Alertmanager and kube-state-metrics, Loki, Tempo, the OpenTelemetry Collector and Grafana. Its containers request 960Mi and are limited to 2496Mi, see [observability](../observability.md#memory). Together with Argo CD, Kyverno, Traefik, cert-manager and the services, it is more than a single-node kind cluster should carry: start-up gets slow and there is no headroom left for load. The local cluster from [local cluster first](0001-local-cluster-first.md) is for fast feedback on the platform parts that change most.

The stack is still needed on a cluster sized for it, such as the cloud cluster set up in #11. Services need the collector address only where the collector runs.

## Decision

Split the applications into two profiles and pick one at bootstrap:

- **core**: the applications in [gitops/apps](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps), synced by `root`. Add-ons, policies, namespaces and services. This runs on the local cluster.
- **full**: core plus the observability stack in [gitops/apps-full](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps-full), synced by a second root application, `root-full`, from [gitops/root-full-app.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/root-full-app.yaml).

`scripts/argocd-bootstrap.sh --profile core|full` applies `root`, and for full also `root-full`. The default is core.

The namespace `observability` stays in core. An empty namespace uses no memory, and keeping it in the `namespaces` application avoids a second application for namespaces.

Services get the collector address from an optional ConfigMap, not from a value in their Application:

- The service chart has the value `telemetry.configMap`. When set, the container reads that ConfigMap with `envFrom` and `optional: true`.
- The full profile creates the ConfigMap `telemetry` in namespace `apps` with `OTEL_EXPORTER_OTLP_ENDPOINT`.
- The service Applications set `telemetry.configMap: telemetry` and are the same in both profiles.

Options compared:

- Two copies of `gitops/apps`, one per profile: every core change would have to be made twice.
- A kustomize overlay per profile under one root: the profile would be a path in `root`, and the hello Application would still need a different value per profile for the collector address.
- Lower memory limits so the whole stack runs on the single-node cluster: the limits would leave no room for load and would differ from the cloud cluster.

## Consequences

- The local cluster has no metrics, logs, traces, dashboards or alerts. Observability is checked on the cloud cluster in #11.
- A cluster runs one profile at a time. Running the bootstrap script with core does not remove `root-full` from a cluster that had full.
- Services read the collector address only when the container starts. The bootstrap script restarts the deployments in `apps` after the ConfigMap exists. A service that starts before it has tracing off until its next restart.
- A new observability application goes in `gitops/apps-full`, not `gitops/apps`.
- metrics-server is not part of core. It is in `gitops/apps-kind`, applied by `root-kind` on kind clusters only, because GKE runs its own. See [Argo CD](../argocd.md#context).
