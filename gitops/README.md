# gitops

- [root-app.yaml](root-app.yaml): the root application. It syncs `apps`.
- [apps](apps): child applications, one file per component, listed in [apps/kustomization.yaml](apps/kustomization.yaml).
- [namespaces](namespaces): namespaces, synced by the `namespaces` application. `observability` has no platform label, so the cluster policies do not apply there.
- [platform-config](platform-config): certificates and the Gateway, synced by the `platform-config` application.

Kyverno is installed by [apps/kyverno.yaml](apps/kyverno.yaml). [apps/policies.yaml](apps/policies.yaml) applies the policies in [policies](../policies) and the exceptions in [policies/exceptions](../policies/exceptions).

The observability stack is installed by [apps/prometheus.yaml](apps/prometheus.yaml), [apps/loki.yaml](apps/loki.yaml), [apps/tempo.yaml](apps/tempo.yaml), [apps/otel-collector.yaml](apps/otel-collector.yaml) and [apps/grafana.yaml](apps/grafana.yaml). [apps/observability-config.yaml](apps/observability-config.yaml) applies the dashboards in [observability](../observability).

Services are deployed from their own charts. [apps/hello.yaml](apps/hello.yaml) deploys the chart in [services/hello](../services/hello/chart) to namespace `apps`.

See [Argo CD](../docs/argocd.md) for how to add an application, [add-ons](../docs/addons.md) for what is installed, [service templates](../docs/templates.md) for how to deploy a service, [cluster policies](../docs/policies.md) for the admission rules, and [observability](../docs/observability.md) for metrics, logs, traces and alerts.
