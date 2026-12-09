# Argo CD sync failure

An application under `root`, `root-full` or `root-kind` does not reach `Synced` and `Healthy`, or keeps going back to `OutOfSync`. See [Argo CD](../argocd.md) and [add-ons](../addons.md) for how the applications are set up.

The commands use the local context `kind-platform`. On the cloud cluster, use `gke-platform`.

## Symptoms

- An application shows `OutOfSync`, `Missing` or `Degraded`, or its sync operation shows `Failed`.
- The sync message says `no matches for kind`, `could not find the requested resource` or `ensure CRDs are installed first`.
- The sync message says `failed calling webhook` and names `cert-manager-webhook` or a Kyverno service, often with `connection refused` or `context deadline exceeded`.
- An application syncs, then shows `OutOfSync` again a moment later, with the same fields each time.
- After `scripts/argocd-bootstrap.sh <branch>`, a child application still shows `main` as its revision.

## Likely causes

1. A custom resource is applied before its CRD exists. This repo orders that with sync waves: `gateway-api-crds` in wave -3, `cert-manager` with its CRDs in wave -2, `kyverno` in wave -1, `policies` in wave 0 and `platform-config`, which creates the issuers, certificates, Gateway and redirect route, in wave 1. A new application that uses one of these kinds but has a lower wave, or none, syncs too early. Root waits for health only because `platform/argocd/values.yaml` adds a health check for Application resources. On a cluster bootstrapped without it, waves do not wait.
2. An admission webhook is not ready during the sync. The cert-manager webhook must answer before `platform-config` can create issuers and certificates. Kyverno's webhook must answer before Pods in `apps` are admitted: `verify-image-signatures` has `failurePolicy: Fail`, so while the Kyverno admission controller is down, every Pod in `apps` is refused.
3. Drift from fields that controllers or webhooks fill in. Argo CD compares the live object with the rendered manifest and finds fields it did not set, such as webhook CA bundles, defaults added by the API server, or a value the chart generates on each render. This repo handles the known cases: `kyverno` compares on the server with `ServerSideDiff=true,IncludeMutationWebhook=true`, and `grafana` ignores the generated `admin-password` and its `checksum/secret` annotation with `RespectIgnoreDifferences=true`. A new application can hit the same problem.
4. An app-of-apps child does not follow a test branch. The root application patches `targetRevision` only into children with the label `follow-root-branch: "true"`, and only when root renders them again. A child without the label stays on `main`. A child with the label keeps the old revision until root resyncs.

## Checks

List the applications and their state:

```bash
kubectl get applications -n argocd --context kind-platform
```

Read the last sync message and the conditions of one application:

```bash
kubectl get application <name> -n argocd --context kind-platform -o jsonpath='{.status.operationState.message}{"\n"}{.status.conditions}{"\n"}'
```

List the resources that are out of sync:

```bash
kubectl get application <name> -n argocd --context kind-platform -o jsonpath='{range .status.resources[?(@.status=="OutOfSync")]}{.kind}/{.namespace}/{.name}{"\n"}{end}'
```

Check the wave of an application:

```bash
kubectl get application <name> -n argocd --context kind-platform -o jsonpath='{.metadata.annotations.argocd\.argoproj\.io/sync-wave}{"\n"}'
```

Check that the CRDs exist:

```bash
kubectl get crd --context kind-platform | grep -E 'gateway.networking.k8s.io|cert-manager.io|kyverno.io'
```

Check that the health check for Application resources is installed:

```bash
kubectl get configmap argocd-cm -n argocd --context kind-platform -o jsonpath='{.data.resource\.customizations\.health\.argoproj\.io_Application}'
```

Check the webhooks and the pods behind them:

```bash
kubectl get pods -n cert-manager --context kind-platform
```

```bash
kubectl get pods -n kyverno --context kind-platform
```

```bash
kubectl get validatingwebhookconfigurations,mutatingwebhookconfigurations --context kind-platform
```

Check which revision a child follows and whether it has the label:

```bash
kubectl get application <name> -n argocd --context kind-platform -o jsonpath='{.spec.source.targetRevision} {.metadata.labels.follow-root-branch}{"\n"}'
```

```bash
kubectl get application root -n argocd --context kind-platform -o jsonpath='{.spec.source.targetRevision}{"\n"}'
```

## Fix

- **CRD order**: give the application a sync wave above the application that installs the CRD, as in [sync waves](../argocd.md#sync-waves). If the health check is missing, run `scripts/argocd-bootstrap.sh` again with the same profile. Once the CRD exists, refresh the application and let automated sync retry:

  ```bash
  kubectl annotate application <name> -n argocd --context kind-platform argocd.argoproj.io/refresh=hard --overwrite
  ```

- **Webhook not ready**: wait until the pods in `cert-manager` or `kyverno` are Ready, then refresh the application as above. If the Kyverno admission controller does not come up, read its logs:

  ```bash
  kubectl logs deployment/kyverno-admission-controller -n kyverno --context kind-platform
  ```

- **Drift**: find the fields in the diff in the UI, see [open the UI](../argocd.md#open-the-ui). If a controller or webhook owns them, either compare on the server, as `kyverno` does, or add `ignoreDifferences` for those fields with `RespectIgnoreDifferences=true`, as `grafana` does. Do not ignore fields that the repo sets.
- **Child not on the branch**: add the label `follow-root-branch: "true"` to the child if it reads from this repo. Then refresh root, so it renders the children with the branch:

  ```bash
  kubectl annotate application root -n argocd --context kind-platform argocd.argoproj.io/refresh=hard --overwrite
  ```

  For `root-full` or `root-kind`, refresh that root. If root itself still shows `main`, run `scripts/argocd-bootstrap.sh <branch>` again, with the same profile and context.

## Prevention

- When you add an application, follow [add an application](../argocd.md#add-an-application): set a sync wave after the CRDs and webhooks it needs, and the label `follow-root-branch: "true"` if it reads from this repo.
- For a chart that generates values on each render or that webhooks change, set the compare options or `ignoreDifferences` in the same pull request.
- After a test branch is merged, run `scripts/argocd-bootstrap.sh` without the branch before the branch is deleted, see [test a branch before merge](../argocd.md#test-a-branch-before-merge).
