# observability

Config for the observability stack that Argo CD applies to namespace `observability`. The charts themselves are installed by the applications in [gitops/apps](../gitops/apps). See [observability](../docs/observability.md).

- [kustomization.yaml](kustomization.yaml): generates one ConfigMap per dashboard with the label `grafana_dashboard: "1"`. The `observability-config` application applies it.
- [dashboards](dashboards): Grafana dashboards as JSON. [services.json](dashboards/services.json) shows request rate, 5xx share, latency, replicas, logs and traces for one service.
- [tests](tests): `promtool` unit tests for the alert rules in [gitops/apps/prometheus.yaml](../gitops/apps/prometheus.yaml). Not applied to the cluster.
