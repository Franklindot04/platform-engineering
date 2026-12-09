# Argo CD

Argo CD syncs the applications under [gitops](https://github.com/Franklindot04/platform-engineering/tree/main/gitops) to the cluster. Which applications depends on the profile, see [Profiles](#profiles).

## What the bootstrap installs

- Argo CD v3.6.4, from the argo-cd Helm chart 10.20.4, in namespace `argocd`. The values are in [platform/argocd/values.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/platform/argocd/values.yaml).
- The `root` application from [gitops/root-app.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/root-app.yaml). It syncs the applications in `gitops/apps`.
- In the full profile, also the `root-full` application from [gitops/root-full-app.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/root-full-app.yaml). It syncs the applications in `gitops/apps-full`.
- On kind clusters, also the `root-kind` application from [gitops/root-kind-app.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/root-kind-app.yaml). It syncs the applications in `gitops/apps-kind`, today only metrics-server.

The repo is public, so Argo CD needs no repo credentials.

## Bootstrap

1. Create the cluster. See [local setup](local-setup.md).

   ```bash
   scripts/cluster-up.sh
   ```

2. Install Argo CD and apply the root application. Applications follow `main`. With no `--profile`, the profile is core. With no `--context`, the kube context is `kind-platform`.

   ```bash
   scripts/argocd-bootstrap.sh
   ```

To run it again, use the same command. It upgrades the release and applies the root application again. The script prints the context, profile and branch in use.

## Profiles

The script takes `--profile core` or `--profile full`. The decision is in [ADR 0007](adr/0007-cluster-profiles.md).

| Profile | Root applications | Applications | Where |
| --- | --- | --- | --- |
| core | `root` | [gitops/apps](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps): add-ons, policies, namespaces and services | The local kind cluster |
| full | `root` and `root-full` | core plus [gitops/apps-full](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps-full): the [observability stack](observability.md) | A cluster sized for the stack, such as the GKE session cluster, see [cloud environment](cloud.md#sessions) |

To bootstrap the full profile:

```bash
scripts/argocd-bootstrap.sh --profile full
```

With full, the script also:

1. Applies `root-full` with the same branch handling as `root`.
2. Waits up to 15 minutes until the ConfigMap `telemetry` exists in namespace `apps`. The `observability-config` application creates it in the last sync wave of `root-full`.
3. Restarts every deployment in `apps` with `kubectl rollout restart`, because services read the collector address only when they start.

## Context

`--context NAME` sets the kube context for every `helm` and `kubectl` call. The default is `kind-platform`, so calls without `--context` work as before.

When the context starts with `kind-`, the script also applies `root-kind` with the same branch handling as `root`. `root-kind` syncs [gitops/apps-kind](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps-kind): metrics-server, because kind has none. GKE runs its own metrics-server, so other contexts do not get `root-kind`.

For the GKE session cluster:

```bash
scripts/argocd-bootstrap.sh --context gke-platform --profile full
```

The namespace `observability` is in core, in [gitops/namespaces](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/namespaces). An empty namespace uses no memory, and the `namespaces` application stays the only one that creates namespaces.

Running the script with core on a cluster that had full does not remove `root-full`. The script prints a note when `root-full` exists. Removing the full profile from a cluster is not scripted. Deleting `root-full` with a cascade deletes its child applications, but, as in [Add an application](#add-an-application), the resources they deployed stay in the cluster.

## Test a branch before merge

Push the branch, then pass its name:

```bash
scripts/argocd-bootstrap.sh <branch>
```

With the full profile:

```bash
scripts/argocd-bootstrap.sh --profile full <branch>
```

The script sets the branch in two places in each root application before it applies it:

- `targetRevision`, so root reads `gitops/apps`, root-full reads `gitops/apps-full` and root-kind reads `gitops/apps-kind`, from the branch.
- The kustomize patch value, so each root sets the same branch on every child application with the label `follow-root-branch: "true"`.

The files in git keep `main`. Root renders the children with the patch, so `selfHeal` keeps them on the branch.

After the merge, run the script without the branch, with the same profile, to go back to `main`. Do this before the branch is deleted, because Argo CD cannot sync from a branch that does not exist.

## Open the UI

Forward the port:

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:80 --context kind-platform
```

Copy the password to the clipboard. The command does not print it.

```bash
kubectl -n argocd get secret argocd-initial-admin-secret --context kind-platform -o jsonpath='{.data.password}' | base64 -d | pbcopy
```

Open <http://localhost:8080> and sign in as `admin`.

Argo CD serves the UI without TLS. The port-forward listens on 127.0.0.1 only.

## Add an application

1. Add one Application file per component under `gitops/apps`, under `gitops/apps-full` for a part of the observability stack, or under `gitops/apps-kind` for a component that only kind clusters need.
2. Add the file name to the `kustomization.yaml` in the same folder: [gitops/apps/kustomization.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/kustomization.yaml), [gitops/apps-full/kustomization.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/kustomization.yaml) or [gitops/apps-kind/kustomization.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-kind/kustomization.yaml).
3. If the application reads from this repo, add the label `follow-root-branch: "true"`. Leave it out when the application uses a Helm chart or another repo.
4. If it must sync before or after other applications, set a sync wave.

When an Application file is removed, its root application deletes the Application. The resources it deployed stay in the cluster.

## Sync waves

The annotation `argocd.argoproj.io/sync-wave` sets the order. Lower numbers sync first, and the default is 0. Root waits until every application in a wave is healthy before it starts the next one. `root`, `root-full` and `root-kind` order their own children only. They sync in parallel. The order is in [add-ons](addons.md#sync-order).

Argo CD does not report health for Application resources by default. [platform/argocd/values.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/platform/argocd/values.yaml) adds the health check from the Argo CD docs, so root can wait. The check reads the health of the child application. It does not read its sync status.

The health check is part of the Argo CD installation. On a cluster that was bootstrapped without it, run `scripts/argocd-bootstrap.sh` again.

## What is turned off

- Dex and notifications are turned off, because nothing in this platform uses them.
- Argo CD does not manage its own installation yet (planned). The bootstrap script installs and upgrades it.
