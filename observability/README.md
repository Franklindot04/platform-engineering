# observability

Config for the observability stack, applied by the `observability-config` application in the full profile. The charts themselves are installed by the applications in [gitops/apps-full](../gitops/apps-full). See [observability](../docs/observability.md).

- [kustomization.yaml](kustomization.yaml): generates one ConfigMap per dashboard in namespace `observability` with the label `grafana_dashboard: "1"`, and the ConfigMap `telemetry` in namespace `apps` with the collector address for services.
- [dashboards](dashboards): Grafana dashboards as JSON. [services.json](dashboards/services.json) shows request rate, 5xx share, latency, replicas, logs and traces for one service.
- [tests](tests): `promtool` unit tests for the alert rules in [gitops/apps-full/prometheus.yaml](../gitops/apps-full/prometheus.yaml). Not applied to the cluster.
