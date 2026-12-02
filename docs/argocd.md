# Argo CD

Argo CD syncs the applications under [gitops](../gitops) to the local cluster.

## What the bootstrap installs

- Argo CD v3.6.4, from the argo-cd Helm chart 10.20.4, in namespace `argocd`. The values are in [platform/argocd/values.yaml](../platform/argocd/values.yaml).
- The `root` application from [gitops/root-app.yaml](../gitops/root-app.yaml). It syncs the applications in `gitops/apps`.

The repo is public, so Argo CD needs no repo credentials.

## Bootstrap

1. Create the cluster. See [local setup](local-setup.md).

   ```bash
   scripts/cluster-up.sh
   ```

2. Install Argo CD and apply the root application. Applications follow `main`.

   ```bash
   scripts/argocd-bootstrap.sh
   ```

To run it again, use the same command. It upgrades the release and applies the root application again.

## Test a branch before merge

Push the branch, then pass its name:

```bash
scripts/argocd-bootstrap.sh <branch>
```

The script sets the branch in two places in the root application before it applies it:

- `targetRevision`, so root reads `gitops/apps` from the branch.
- The kustomize patch value, so root sets the same branch on every child application with the label `follow-root-branch: "true"`.

The files in git keep `main`. Root renders the children with the patch, so `selfHeal` keeps them on the branch.

After the merge, run the script with no argument to go back to `main`. Do this before the branch is deleted, because Argo CD cannot sync from a branch that does not exist.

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

1. Add one Application file per component under `gitops/apps`.
2. Add the file name to [gitops/apps/kustomization.yaml](../gitops/apps/kustomization.yaml).
3. If the application reads from this repo, add the label `follow-root-branch: "true"`. Leave it out when `targetRevision` is a Helm chart version.

When an Application file is removed, root deletes the Application. The resources it deployed stay in the cluster.

## What is turned off

- Dex and notifications are turned off to save memory.
- Argo CD does not manage its own installation yet (planned). The bootstrap script installs and upgrades it.
