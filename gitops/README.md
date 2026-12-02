# gitops

- [root-app.yaml](root-app.yaml): the root application. It syncs `apps`.
- [apps](apps): child applications, one file per component, listed in [apps/kustomization.yaml](apps/kustomization.yaml).
- [namespaces](namespaces): namespaces, synced by the `namespaces` application.

See [Argo CD](../docs/argocd.md) for how to add an application.

The platform add-ons are planned, not built. Issue #5 adds them.
