# Policy rejected a deployment

Kyverno denied a Pod or a workload in a namespace with the platform label. See [cluster policies](../policies.md) for the rules and [image supply chain](../supply-chain.md) for how images are signed.

The commands use the local context `kind-platform`. On the cloud cluster, use `gke-platform`.

## Symptoms

- `kubectl apply`, `helm install` or `kubectl run` fails with `admission webhook "<name>" denied the request`, followed by the policy names and their messages. The webhook name says which kind of policy denied it:
  - `vpol.validate.kyverno.svc-fail`: one or more of the four ValidatingPolicies. One denial lists every policy the pod breaks, each with its message.
  - `ivpol.mutate.kyverno.svc-fail-finegrained-verify-image-signatures`: the ImageValidatingPolicy `verify-image-signatures`, when it cannot resolve the image to a digest. The message starts with `Policy verify-image-signatures error: failed to update digest`.
- An Argo CD application shows a failed sync, and its sync message has the same denial.
- A Deployment exists, but has no new pods, and its ReplicaSet has `FailedCreate` events.

## Where the policies apply

Every rule matches Pods on create and update in namespaces with the label `app.kubernetes.io/part-of: platform-engineering`. Today that is `apps`. Namespaces `dev`, `observability` and the add-on namespaces are not checked.

For Deployments, StatefulSets, DaemonSets, Jobs and CronJobs, Kyverno also checks the pod template, so most denials show up when the workload is applied, not when its pods are created.

## Likely causes

1. The image is not from the platform registry, for example `demo:dev` from `scripts/load-image.sh` or an image from Docker Hub. A pod started with `kubectl run` also breaks `require-resources` and `require-labels`, so all three show up in one denial.
2. The image is in the platform registry, but `verify-image-signatures` cannot resolve it to a digest: the tag was never pushed, such as an image from a pull request run, or the package is still private. The policy fails closed and denies the image before it checks a signature. The message ends with the registry error, for example `MANIFEST_UNKNOWN: manifest unknown`.
3. The image exists in the platform registry but has no signature from the images workflow on `main`, for example an image pushed by hand or from a fork.
4. The image has no tag, or the tag is `latest`.
5. A container has no `requests.cpu`, `requests.memory` or `limits.memory`.
6. The pod template lacks `app.kubernetes.io/name` or `app.kubernetes.io/part-of`.
7. The Kyverno admission controller is not ready. `verify-image-signatures` fails closed, so every Pod in `apps` is refused until it is back.

## Read the denial

The message names each policy that denied the pod and, for the four ValidatingPolicies, the containers that break it. Match the policy name to the table:

| Policy | Denies when | Fix |
| --- | --- | --- |
| `verify-image-signatures` | An image from `ghcr.io/franklindot04/platform-engineering/` cannot be resolved to a digest, or has no keyless signature from `https://github.com/Franklindot04/platform-engineering/.github/workflows/images.yml@refs/heads/main`, issuer `https://token.actions.githubusercontent.com` | Use the image the images workflow published on `main`, by digest, from the job summary, and make the package public, see [package visibility](../supply-chain.md#package-visibility). Set `image.repository` and `image.digest` in the Application, as `gitops/apps/hello.yaml` does. At the signature check the message is `Image signature check failed. Use an image published by the images workflow on main, by digest. See docs/supply-chain.md.` |
| `restrict-image-registries` | An image does not start with `ghcr.io/franklindot04/platform-engineering/`. The message says to use an image from there, published by the images workflow, and names the containers that are not allowed | Publish the image through the images workflow. Run local images in a namespace without the platform label, such as `dev` |
| `disallow-latest-tag` | An image has no tag and no digest, or the tag is `latest` | Set `image.digest`. A version tag passes this rule, but deploy by digest, because the signature belongs to the digest and a tag can move |
| `require-resources` | A container or init container lacks `requests.cpu`, `requests.memory` or `limits.memory`. The message asks to set `resources.requests.cpu`, `resources.requests.memory` and `resources.limits.memory` and names the containers | Set all three. The chart defaults in `services/<name>/chart/values.yaml` pass |
| `require-labels` | The pod lacks `app.kubernetes.io/name` or `app.kubernetes.io/part-of`. The message asks to add the missing labels to the pod template | Add both to the pod template. The service chart sets them |

A tag without a digest is not denied by itself. In this repo it fails when the chart is used without `image.digest`, because the image is then `<repository>:<tag>` with the chart default tag `dev`. With the chart default repository, `restrict-image-registries` denies it. With the platform repository, the images workflow publishes no `dev` tag, so `verify-image-signatures` cannot resolve the digest and denies it before any signature check.

## Checks

Reproduce the denial without creating anything. For a manifest:

```bash
kubectl apply --dry-run=server -f <file> --context kind-platform
```

For a service chart with the values from its Application:

```bash
helm template <name> services/<name>/chart --namespace apps --set image.repository=ghcr.io/franklindot04/platform-engineering/<name> --set image.digest=<digest> | kubectl apply --dry-run=server -n apps --context kind-platform -f -
```

Find denials of pods that a controller creates:

```bash
kubectl get events -n apps --context kind-platform --field-selector reason=FailedCreate
```

Check which namespaces have the platform label:

```bash
kubectl get namespaces -l app.kubernetes.io/part-of=platform-engineering --context kind-platform
```

Check that the Kyverno admission controller is ready and the policies are loaded:

```bash
kubectl get pods -n kyverno --context kind-platform
```

```bash
kubectl get validatingpolicies,imagevalidatingpolicies --context kind-platform
```

Check the signature of an image, with cosign installed, as in [verify an image](../supply-chain.md#verify-an-image):

```bash
cosign verify ghcr.io/franklindot04/platform-engineering/<name>@<digest> \
  --certificate-identity https://github.com/Franklindot04/platform-engineering/.github/workflows/images.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

Run the CLI tests for the four rules that CI checks:

```bash
kyverno test policies/tests
```

## Fix

Change the workload, not the policy. Use the fix in the table for the policy that the message names, commit it, and let Argo CD sync. For a local try-out of an unsigned image, use namespace `dev`, see [build and load the image](../templates.md#build-and-load-the-image).

If Kyverno was not ready, wait until its pods are Ready, then retry the sync or the apply.

### Request an exception

When a workload cannot meet a rule for a good reason:

1. Open a pull request that adds one PolicyException in namespace `kyverno`, in its own file under `policies/exceptions/`. Kyverno reads exceptions from that namespace only.
2. Match as narrowly as you can: the one policy, the namespace and the pod name prefix. See the example in [request an exception](../policies.md#request-an-exception).
3. In the description, say why the exception is needed and how long it should stay.
4. The code owners in `.github/CODEOWNERS` review it. The `policies` application applies it once the pull request is merged.

Remove the exception in a later pull request when the reason is gone.

## Prevention

- Create services from the template, with `scripts/new-service.sh` or the portal. The chart passes the label and resource rules.
- Deploy to `apps` only images from the images workflow on `main`, by digest.
- Keep the policy tests in `policies/tests` up to date when a rule changes. The policies workflow runs them on every pull request that touches `policies`, `templates` or `services`.
