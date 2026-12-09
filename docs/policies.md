# Cluster policies

Kyverno checks pods when they are created or updated. The policies are in [policies](https://github.com/Franklindot04/platform-engineering/tree/main/policies). The [policies application](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/policies.yaml) applies the YAML files directly in that folder and in [policies/exceptions](https://github.com/Franklindot04/platform-engineering/tree/main/policies/exceptions). [policies/tests](https://github.com/Franklindot04/platform-engineering/tree/main/policies/tests) is not applied. The reasons for Kyverno are in [decision record 0005](adr/0005-kyverno-for-admission-policy.md).

## Scope

Every rule matches Pods on create and update in namespaces with the label `app.kubernetes.io/part-of: platform-engineering`. Today that is the `apps` namespace. Other namespaces, including `dev`, are not checked.

The rules deny requests that break them. For Deployments, StatefulSets, DaemonSets, Jobs and CronJobs, Kyverno also generates matching rules for the pod template, so a bad workload is rejected when it is applied, not later when its pods are created.

## Rules

| Policy | Kind | What it checks |
| --- | --- | --- |
| [require-labels](https://github.com/Franklindot04/platform-engineering/blob/main/policies/require-labels.yaml) | ValidatingPolicy | The pod has the labels `app.kubernetes.io/name` and `app.kubernetes.io/part-of` |
| [require-resources](https://github.com/Franklindot04/platform-engineering/blob/main/policies/require-resources.yaml) | ValidatingPolicy | Every container and init container sets `requests.cpu`, `requests.memory` and `limits.memory` |
| [disallow-latest-tag](https://github.com/Franklindot04/platform-engineering/blob/main/policies/disallow-latest-tag.yaml) | ValidatingPolicy | Every image has a tag or a digest, and the tag is not `latest` |
| [restrict-image-registries](https://github.com/Franklindot04/platform-engineering/blob/main/policies/restrict-image-registries.yaml) | ValidatingPolicy | Every image starts with `ghcr.io/franklindot04/platform-engineering/` |
| [verify-image-signatures](https://github.com/Franklindot04/platform-engineering/blob/main/policies/verify-image-signatures.yaml) | ImageValidatingPolicy | Images from `ghcr.io/franklindot04/platform-engineering/` are signed keyless by the images workflow on `main` |

The signature rule accepts this identity and issuer:

- identity: `https://github.com/Franklindot04/platform-engineering/.github/workflows/images.yml@refs/heads/main`
- issuer: `https://token.actions.githubusercontent.com`

These are the values from [image supply chain](supply-chain.md#verify-an-image). The denial messages name the containers that break a rule and say what to change.

Kyverno runs with one admission controller replica. The background, cleanup and reports controllers are off. The policies are checked at admission only, none of them generate or change existing resources, and there are no policy reports.

While the Kyverno admission controller is not ready, Pods in platform-labelled namespaces are refused, because the signature check fails closed. See [gitops/apps/kyverno.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/kyverno.yaml).

## Tests in CI

The [policies workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/policies.yml) runs on pull requests and pushes to `main` that change `policies`, `templates`, `services` or the workflow. It:

1. Downloads the Kyverno CLI v1.20.0 and its `checksums.txt` from the Kyverno release, and checks the SHA-256 of the archive before it extracts it.
2. Runs `kyverno test policies/tests`. The test Pods in [policies/tests/resources.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/policies/tests/resources.yaml) pass and fail the label, resources, latest tag and registry rules.
3. Renders `services/hello/chart` with the image values from [gitops/apps/hello.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/hello.yaml), and runs `kyverno apply` with the same four policies against it.

To run the tests locally with the Kyverno CLI installed:

```bash
kyverno test policies/tests
```

## Image signatures are checked live

The signature rule needs the registry and the Sigstore transparency log, so CI does not test it. Check it on the cluster:

1. The `hello` pod in namespace `apps` runs the signed image by digest. Its status is Running.
2. A pod with an image from the platform registry that is not signed by the workflow is denied. The local `hello:dev` image is denied by the registry rule before that.

```bash
kubectl get pods -n apps --context kind-platform
```

```bash
kubectl run unsigned-check -n apps --context kind-platform --image=ghcr.io/franklindot04/platform-engineering/hello:unsigned --dry-run=server
```

The second command is expected to fail with a message from `verify-image-signatures`, or from another rule if the pod also breaks it.

## Request an exception

Open a pull request that adds a PolicyException in namespace `kyverno`, in a file under `policies/exceptions/`. Kyverno reads exceptions only from that namespace. The code owners review it. Say why the exception is needed and how long it should stay.

The `policies` application applies the files in `policies/exceptions`, so the exception takes effect when the pull request is merged.

Example, not applied:

```yaml
apiVersion: policies.kyverno.io/v1
kind: PolicyException
metadata:
  name: hello-debug-image
  namespace: kyverno
spec:
  policyRefs:
    - name: restrict-image-registries
      kind: ValidatingPolicy
  matchConditions:
    - name: hello-debug-pod
      expression: "object.metadata.namespace == 'apps' && object.metadata.name.startsWith('hello-debug')"
```
