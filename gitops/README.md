# gitops

- [root-app.yaml](root-app.yaml): the root application of the core profile. It syncs `apps`.
- [root-full-app.yaml](root-full-app.yaml): the second root application of the full profile. It syncs `apps-full`. The bootstrap script applies it only with `--profile full`.
- [apps](apps): child applications of the core profile, one file per component, listed in [apps/kustomization.yaml](apps/kustomization.yaml).
- [apps-full](apps-full): the observability stack, added on top of core in the full profile, listed in [apps-full/kustomization.yaml](apps-full/kustomization.yaml).
- [root-kind-app.yaml](root-kind-app.yaml): the root application for kind clusters. It syncs `apps-kind`. The bootstrap script applies it when the kube context starts with `kind-`.
- [apps-kind](apps-kind): applications for kind clusters only, listed in [apps-kind/kustomization.yaml](apps-kind/kustomization.yaml). Today only metrics-server, because GKE runs its own.
- [namespaces](namespaces): namespaces, synced by the `namespaces` application. `observability` is in core, so it exists in both profiles and is empty in core. It has no platform label, so the cluster policies do not apply there.
- [platform-config](platform-config): certificates, the Gateway and the HTTP to HTTPS redirect, synced by the `platform-config` application.

Kyverno is installed by [apps/kyverno.yaml](apps/kyverno.yaml). [apps/policies.yaml](apps/policies.yaml) applies the policies in [policies](../policies) and the exceptions in [policies/exceptions](../policies/exceptions).

In the full profile, the observability stack is installed by [apps-full/prometheus.yaml](apps-full/prometheus.yaml), [apps-full/loki.yaml](apps-full/loki.yaml), [apps-full/tempo.yaml](apps-full/tempo.yaml), [apps-full/otel-collector.yaml](apps-full/otel-collector.yaml) and [apps-full/grafana.yaml](apps-full/grafana.yaml). [apps-full/observability-config.yaml](apps-full/observability-config.yaml) applies the dashboards and the ConfigMap `telemetry` in [observability](../observability).

Services are deployed from their own charts. [apps/hello.yaml](apps/hello.yaml) deploys the chart in [services/hello](../services/hello/chart) to namespace `apps`.

See [Argo CD](../docs/argocd.md) for the profiles and how to add an application, [add-ons](../docs/addons.md) for what is installed, [service templates](../docs/templates.md) for how to deploy a service, [cluster policies](../docs/policies.md) for the admission rules, and [observability](../docs/observability.md) for metrics, logs, traces and alerts.
