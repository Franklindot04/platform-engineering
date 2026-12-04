# gitops

- [root-app.yaml](root-app.yaml): the root application. It syncs `apps`.
- [apps](apps): child applications, one file per component, listed in [apps/kustomization.yaml](apps/kustomization.yaml).
- [namespaces](namespaces): namespaces, synced by the `namespaces` application.
- [platform-config](platform-config): certificates, the Gateway and a sample route, synced by the `platform-config` application.

Services are deployed from their own charts. [apps/hello.yaml](apps/hello.yaml) deploys the chart in [services/hello](../services/hello/chart) to namespace `apps`.

See [Argo CD](../docs/argocd.md) for how to add an application, [add-ons](../docs/addons.md) for what is installed, and [service templates](../docs/templates.md) for how to deploy a service.
