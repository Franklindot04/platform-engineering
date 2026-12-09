# Walkthrough

This page goes from an empty laptop to a running, signed and monitored service, in the order the platform was built. Each step says what to run, what to expect and which guide has the details.

The local kind cluster runs the core profile: Argo CD, the add-ons, the policies and the services. Metrics, logs, traces, dashboards and alerts run in the full profile on the cloud cluster, see [The full profile on the cloud cluster](#the-full-profile-on-the-cloud-cluster).

Run every command from the repo root unless the step says otherwise. The examples create a service named `demo`. Use any lowercase DNS label.

## Prerequisites

The versions are the ones the guides were checked with. Newer versions usually work.

| Tool | Version in use | Check | Needed for |
| --- | --- | --- | --- |
| Docker Desktop | Docker 29.9.2 | `docker version` | the kind cluster and image builds |
| kind | v0.33.0 | `kind version` | the local cluster |
| kubectl | v1.36.1 | `kubectl version --client` | every cluster step |
| helm | v4.1.4 | `helm version` | the Argo CD bootstrap and a local service install |
| git | any | `git --version` | cloning the repo and `scripts/load-image.sh` |
| curl | any | `curl --version` | calling the services |
| Go | the `go` line in `templates/go-service/go.mod` | `go version` | testing a new service |
| Node | 24, with corepack | `node --version` and `corepack --version` | the developer portal |

Optional:

| Tool | Version in use | Check | Needed for |
| --- | --- | --- | --- |
| Kyverno CLI | v1.20.0 | `kyverno version` | running the policy tests locally |
| cosign | any | `cosign version` | verifying an image signature by hand |
| pre-commit | 4.7.0, as in CI | `pre-commit --version` | running the pull request checks locally |

The cloud cluster needs more tools. They are listed in [cloud environment](cloud.md#one-time-setup).

Docker Desktop needs enough memory for the core profile, see [local setup](local-setup.md#resources). Ports 80 and 443 on 127.0.0.1 must be free.

Details: [local setup](local-setup.md#tools).

## 1. Clone the repo

```bash
git clone https://github.com/Franklindot04/platform-engineering.git
```

```bash
cd platform-engineering
```

## 2. Create the kind cluster

Start Docker Desktop, then:

```bash
scripts/cluster-up.sh
```

Expect the kind output for creating the cluster `platform`, then one node from `kubectl get nodes` with status `Ready`. Run it again and it prints `kind cluster platform already exists` and changes nothing.

The kube context is `kind-platform`:

```bash
kubectl get nodes --context kind-platform
```

If the cluster does not come up, see the runbook [cluster does not start](runbooks/cluster-does-not-start.md).

Details: [local setup](local-setup.md#create-the-cluster).

## 3. Bootstrap Argo CD with the core profile

```bash
scripts/argocd-bootstrap.sh
```

Expect the line `context: kind-platform, profile: core, branch: main`, the Helm release output for `argocd`, and at the end the list of applications in namespace `argocd`. The script applies `root` and, because the context starts with `kind-`, also `root-kind`.

Details: [Argo CD](argocd.md#bootstrap).

## 4. Check the applications

Argo CD syncs the children of `root` in waves, so the first sync takes a few minutes.

```bash
kubectl get applications -n argocd --context kind-platform
```

Expect 11 applications, all `Synced` and `Healthy` once the last wave is done: `cert-manager`, `gateway-api-crds`, `hello`, `kyverno`, `metrics-server`, `namespaces`, `platform-config`, `policies`, `root`, `root-kind` and `traefik`. `metrics-server` comes from `root-kind`, the others from `root`.

To watch it in the UI, see [open the UI](argocd.md#open-the-ui). If an application stays `OutOfSync` or `Degraded`, see the runbook [Argo CD sync failure](runbooks/argocd-sync-failure.md).

Details: [add-ons](addons.md#sync-order).

## 5. Reach hello through the gateway

Save the local CA certificate, which signs the gateway certificate:

```bash
kubectl get secret local-ca -n cert-manager --context kind-platform -o jsonpath='{.data.ca\.crt}' | base64 -d > /tmp/platform-ca.crt
```

Call `hello` over HTTPS:

```bash
curl --cacert /tmp/platform-ca.crt --resolve hello.platform.test:443:127.0.0.1 https://hello.platform.test
```

The request returns 200 with a JSON object that has the service name `hello` and its version.

Call it over plain HTTP:

```bash
curl -i --resolve hello.platform.test:80:127.0.0.1 http://hello.platform.test
```

Expect these two lines in the output:

```text
HTTP/1.1 301 Moved Permanently
Location: https://hello.platform.test/
```

No service is served on plain HTTP. Traefik loads new routes a few seconds after Argo CD reports them synced, so if the HTTP request prints nothing right after the applications turn `Healthy`, wait a few seconds and run it again.

Details: [add-ons](addons.md#routing).

## 6. Create a service with the script

```bash
scripts/new-service.sh demo
```

Expect `created services/demo` and four next steps: test, load the image, add the Application and add the service to the CI matrix.

Test it:

```bash
cd services/demo && go vet ./... && go test ./...
```

`go test` prints `ok` for the package. Go back to the repo root afterwards.

Details: [service templates](templates.md#create-a-service).

## 7. Create a service with the portal

The portal does the same as the script, but opens a pull request instead of writing to your checkout. Use a different name from step 6, or skip one of the two.

1. Create a fine-grained GitHub token as in [create a GitHub token](portal.md#create-a-github-token), then save it:

   ```bash
   scripts/portal-token.sh
   ```

   Expect only a confirmation. The token goes to `portal/.env`, which git ignores.

2. Install the packages once:

   ```bash
   corepack enable
   ```

   ```bash
   cd portal && yarn install
   ```

3. From the repo root, start the portal:

   ```bash
   scripts/portal-start.sh
   ```

   The backend starts first on port 7007. Once it answers, the app starts on port 3000.

4. Open <http://localhost:3000>, sign in as guest, choose Create, then Go service, and enter a name and a description.

Expect a result page with a link to a pull request on the branch `feat/new-service-<name>`, titled `Add the <name> service`. Its description lists the same next steps as the script.

Stop the portal with Ctrl+C.

Details: [developer portal](portal.md#create-a-service-from-the-portal).

## 8. Build and load the image

```bash
scripts/load-image.sh demo
```

Expect the Docker build and the kind load, then three notes. No deployment exists yet, so the script ends with the last line below:

```text
note: demo:dev is built locally and is not signed.
note: namespaces with the label app.kubernetes.io/part-of=platform-engineering reject it.
note: use namespace dev or another namespace without that label.
loaded demo:dev; no deployment demo in namespace dev, so nothing to restart
```

The script does not create the namespace or the deployment. To run the local image, install the chart into `dev`. The chart defaults already point at `demo:dev`:

```bash
kubectl create namespace dev --context kind-platform
```

```bash
helm install demo services/demo/chart --namespace dev --kube-context kind-platform
```

Expect `STATUS: deployed`. Wait for the rollout:

```bash
kubectl rollout status deployment/demo -n dev --context kind-platform
```

The Gateway does not accept routes from `dev`, so reach the service with a port-forward:

```bash
kubectl port-forward svc/demo -n dev 8080:80 --context kind-platform
```

In a second terminal:

```bash
curl http://127.0.0.1:8080/
```

The request returns 200 with a JSON object that has the service name `demo` and the short commit as its version. After a code change, run `scripts/load-image.sh demo` again. It rebuilds, loads and restarts the deployment in `dev`.

Details: [service templates](templates.md#build-and-load-the-image).

## 9. See how the policies treat signed and unsigned images

The policies apply to pods in namespaces with the label `app.kubernetes.io/part-of: platform-engineering`. Today that is `apps`. Namespaces `dev` and `observability` are not checked.

The signed `hello` image runs in `apps`:

```bash
kubectl get pods -n apps --context kind-platform
```

Expect the `hello` pod with status `Running`.

Try an image reference in the platform registry that the images workflow never published:

```bash
kubectl run unsigned-check -n apps --context kind-platform --image=ghcr.io/franklindot04/platform-engineering/hello:unsigned --dry-run=server
```

The tag `hello:unsigned` does not exist in the registry. Expect a denial from the admission webhook `ivpol.mutate.kyverno.svc-fail-finegrained-verify-image-signatures`, with `Policy verify-image-signatures error: failed to update digest: failed to resolve digest for image ghcr.io/franklindot04/platform-engineering/hello:unsigned` and `MANIFEST_UNKNOWN: manifest unknown` at the end. This shows that `verify-image-signatures` fails closed: it denies any image it cannot resolve to a digest and verify, before a signature is even checked.

An image that exists in the registry but has no signature from the images workflow on `main` is denied by the same policy, at the signature check. The message for that case, from `policies/verify-image-signatures.yaml`, is `Image signature check failed. Use an image published by the images workflow on main, by digest. See docs/supply-chain.md.`

Try the local image in `apps`:

```bash
kubectl run demo-local -n apps --context kind-platform --image=demo:dev --dry-run=server
```

Expect a denial from the admission webhook `vpol.validate.kyverno.svc-fail` that names three policies. `kubectl run` sets no `app.kubernetes.io` labels and no resources, so the pod breaks two rules besides the registry rule:

| Policy | What it asks for | Fix |
| --- | --- | --- |
| `require-resources` | `resources.requests.cpu`, `resources.requests.memory` and `resources.limits.memory` on every container | Set all three. The service chart sets them |
| `restrict-image-registries` | An image from `ghcr.io/franklindot04/platform-engineering/`, published by the images workflow | Publish the image through the images workflow, as in step 10. Run local images in `dev` |
| `require-labels` | `app.kubernetes.io/name` and `app.kubernetes.io/part-of` on the pod template | Add both labels. The service chart sets them |

The runbook [policy rejected a deployment](runbooks/policy-rejected-deployment.md) explains every policy and its fix.

What is enforced where:

| Where | What is checked |
| --- | --- |
| Admission, namespace `apps` | All five policies: labels, resources, a tag or digest that is not `latest`, the platform registry, and the signature from the images workflow on `main` |
| Admission, other namespaces | Nothing |
| CI, policies workflow | `kyverno test policies/tests` for the label, resources, latest tag and registry rules, and the same four rules against the rendered `hello` chart |
| CI, images workflow | A Grype scan of the SBOM on every pull request. A critical finding fails the check |

The signature rule needs the registry and the transparency log, so CI does not test it. It is checked live on the cluster, as above.

Details: [cluster policies](policies.md), [image supply chain](supply-chain.md).

## 10. Deploy the service through GitOps

A service in `apps` needs an image that the images workflow built, scanned and signed on `main`. That takes two pull requests.

1. Open a pull request with `services/demo`, and add `services/demo` to the matrix in `.github/workflows/services.yml`. On the pull request, the images workflow builds and scans `demo:pr`. Nothing is pushed.
2. Merge it. On `main`, the images workflow pushes `ghcr.io/franklindot04/platform-engineering/demo:<commit SHA>`, signs it and attaches the SBOM. The job summary shows the image with its digest.
3. The first push of a service creates a private package. Set its visibility to public in the package settings on GitHub, see [package visibility](supply-chain.md#package-visibility).
4. Copy `gitops/apps/hello.yaml` to `gitops/apps/demo.yaml`. Change the name to `demo`, the path to `services/demo/chart`, the image repository to `ghcr.io/franklindot04/platform-engineering/demo` and the digest to the one from the job summary. Add `demo.yaml` to `gitops/apps/kustomization.yaml`.
5. Open a pull request with the two files and merge it. `root` picks up the new Application and syncs it in wave 2.

To try step 4 on the cluster before the merge, push the branch and run `scripts/argocd-bootstrap.sh <branch>`. Run `scripts/argocd-bootstrap.sh` again after the merge to go back to `main`. See [test a branch before merge](argocd.md#test-a-branch-before-merge).

Check it:

```bash
kubectl get application demo -n argocd --context kind-platform
```

Until both pull requests are merged, this returns `NotFound`.

```bash
curl --cacert /tmp/platform-ca.crt --resolve demo.platform.test:443:127.0.0.1 https://demo.platform.test
```

After the second merge, expect `Synced` and `Healthy`, then a JSON object with the service name `demo`.

Details: [service templates](templates.md#deploy-through-gitops), [verify an image](supply-chain.md#verify-an-image).

## 11. See the checks a pull request runs

Every pull request runs `checks`. The other workflows run when the pull request changes their paths:

| Workflow | Runs when a pull request changes | What it does |
| --- | --- | --- |
| `checks` | anything | `pre-commit run --all-files`: whitespace, end of file, YAML, merge markers, line endings, yamllint, actionlint, shellcheck, link check |
| `services` | `templates`, `services` | `go vet`, `go test`, `helm lint` and `docker build` for each directory in the matrix |
| `images` | `services` | Builds each image, generates the SBOM and scans it |
| `policies` | `policies`, `templates`, `services` | Kyverno CLI tests and the rules against the rendered `hello` chart |
| `portal` | `portal`, `catalog`, `templates`, `services/*/catalog-info.yaml` | Type check, the rename action test, the backend build and the catalog check |
| `observability` | `observability`, `gitops/apps-full/prometheus.yaml` | `promtool` rule tests and a JSON check of the dashboards |
| `terraform` | `infrastructure` | Format and validate, and a read-only plan once the repository secrets are set |
| `docs` | `docs`, `zensical.toml`, `docs/requirements.txt` | The strict build of this site |

Each workflow also runs when its own file changes. Run the first one locally before you push:

```bash
pre-commit run --all-files
```

Expect every hook to pass.

The workflow files are in [.github/workflows](https://github.com/Franklindot04/platform-engineering/tree/main/.github/workflows). Details: [README checks](https://github.com/Franklindot04/platform-engineering/blob/main/README.md#checks).

## The full profile on the cloud cluster

Metrics, logs, traces, dashboards and alerts run in the full profile on the GKE session cluster, not on the local cluster. See [ADR 0007](adr/0007-cluster-profiles.md).

The cloud cluster costs money while it runs. Every session starts with the budget alert from the foundation already in place, and ends with `scripts/cloud-down.sh`.

The order:

1. Once: apply the foundation in `infrastructure/bootstrap`. It creates the budget alert before anything else that is billed, the state bucket and the identity for CI. See [one-time setup](cloud.md#one-time-setup).
2. Once: set the repository secrets for the plan job. See [GitHub repository secrets](cloud.md#github-repository-secrets).
3. Each session: `scripts/cloud-up.sh` creates the cluster and the context `gke-platform`.
4. Each session: `scripts/argocd-bootstrap.sh --context gke-platform --profile full` installs Argo CD, the core profile and the observability stack, and restarts the services so they send traces.
5. Each session: reach `hello` through a port-forward to Traefik, see [sessions](cloud.md#sessions).
6. Each session: open Grafana, check the **Services** dashboard, follow a log line to its trace, and check the alert rules in Prometheus. See [observability](observability.md#open-the-uis) and the runbook [finding a trace](runbooks/finding-a-trace.md).
7. Each session: `scripts/cloud-down.sh` destroys the cluster and checks that nothing is left. Every count it prints must be 0.

## Tear down

1. Stop the portal and any port-forward with Ctrl+C.
2. Remove the local install of `demo`:

   ```bash
   helm uninstall demo --namespace dev --kube-context kind-platform
   ```

   ```bash
   kubectl delete namespace dev --context kind-platform
   ```

3. Delete the kind cluster. This also removes the context `kind-platform`:

   ```bash
   scripts/cluster-down.sh
   ```

4. If a cloud session is still running, destroy it and check that every count is 0:

   ```bash
   scripts/cloud-down.sh
   ```

5. Remove the CA file:

   ```bash
   rm /tmp/platform-ca.crt
   ```

The foundation in `infrastructure/bootstrap` stays. It is applied once and never destroyed by a session.
