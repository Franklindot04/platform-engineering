# Service templates

The first template is [templates/go-service](https://github.com/Franklindot04/platform-engineering/tree/main/templates/go-service): a Go HTTP service with a Dockerfile and a Helm chart. [services/hello](https://github.com/Franklindot04/platform-engineering/tree/main/services/hello) was created from it.

## Create a service

There are two ways to create a service. Both give the same result:

- `scripts/new-service.sh <name>` creates the folder in your checkout.
- The template `Go service` in the [developer portal](portal.md#create-a-service-from-the-portal), defined in [templates/portal-template.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/templates/portal-template.yaml), opens a pull request with the folder.

The two replacements, first `templates/go-service` with `services/<name>`, then `go-service` with `<name>`, are in both places: in `scripts/new-service.sh` and in the portal action `platform:service:rename`. They must stay the same. A change to one needs the same change to the other.

With the script, from the repo root:

```bash
scripts/new-service.sh <name>
```

The name must be a lowercase DNS label: letters, digits and hyphens, at most 63 characters. The script refuses a name that already exists under `services`.

It copies the template to `services/<name>` and replaces `go-service` with the name in:

- the Go module path in `go.mod`
- the `SERVICE_NAME` default in `main.go`
- the chart name in `chart/Chart.yaml`
- the image repository and route hostname in `chart/values.yaml`
- the component name and source location in `catalog-info.yaml`, so the service shows up in the [portal catalog](portal.md#add-a-component-to-the-catalog)
- the README

Then check the new service:

```bash
cd services/<name>
go vet ./...
go test ./...
```

Add `services/<name>` to the matrix in [.github/workflows/services.yml](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/services.yml), so pull requests build and test it.

## Build and load the image

CI publishes signed images to GitHub Container Registry, see [CI images](#ci-images). The `apps` namespace accepts only those images. To try a local build, load it into kind and run it in a namespace without the platform label.

```bash
scripts/load-image.sh <name> [namespace]
```

The script needs docker and kind, and the cluster from [local setup](local-setup.md). It:

1. Builds `services/<name>` with the tag `<name>:dev`. The version in the binary is the short commit of `HEAD`.
2. Loads the image into the `platform` kind cluster.
3. Prints that the image is not signed and that namespaces with the label `app.kubernetes.io/part-of: platform-engineering` reject it.
4. If the deployment `<name>` exists in the namespace, restarts it and waits for the rollout. The namespace defaults to `dev`. This step needs kubectl.

The script does not create the namespace or the deployment. The Gateway accepts routes only from namespaces with the platform label, so use `kubectl port-forward` to reach a service in `dev`.

## Deploy through GitOps

Add an Application file under [gitops/apps](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps) and list it in [gitops/apps/kustomization.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/kustomization.yaml). [gitops/apps/hello.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/hello.yaml) is the example:

- source: this repo, path `services/<name>/chart`
- label `follow-root-branch: "true"`, so a branch run with `scripts/argocd-bootstrap.sh <branch>` uses the chart from that branch
- sync wave `2`, after `platform-config`, which creates the Gateway
- Helm values set the image repository `ghcr.io/franklindot04/platform-engineering/<name>`, the digest of the signed image and pull policy `IfNotPresent`
- Helm value `telemetry.configMap: telemetry`, see [Tracing](#tracing)
- destination namespace `apps`
- automated sync with prune and selfHeal

See [Argo CD](argocd.md#add-an-application) for the general steps.

The chart creates a ServiceAccount, Deployment, Service and HTTPRoute. The Service has two ports: `http` (80 to container port 8080) and `metrics` (9090). The route attaches to the `https` listener of the `platform` Gateway with the hostname `<name>.platform.test` and uses port 80 only. The listener is set by `route.parentRef.sectionName` in the chart values. Plain HTTP requests go to the `http` listener, where the route `http-to-https` answers with a 301 to HTTPS, see [add-ons](addons.md#routing).

Call the service through the Gateway. The CA file comes from [add-ons](addons.md#test-the-route).

```bash
curl --cacert /tmp/platform-ca.crt --resolve hello.platform.test:443:127.0.0.1 https://hello.platform.test
```

## Endpoints

The service listens on two ports. The main port is `PORT`, default 8080:

| Path | Response |
| --- | --- |
| `GET /` | JSON with the service name and version |
| `GET /healthz` | 200 while the process runs. Used by the liveness probe |
| `GET /readyz` | 200 when ready, 503 after shutdown starts. Used by the readiness probe |

The metrics port is `METRICS_PORT`, default 9090:

| Path | Response |
| --- | --- |
| `GET /metrics` | Prometheus metrics: `http_requests_total` and `http_request_duration_seconds` by method, route and status code, plus Go runtime and process metrics |

The main port returns 404 for `/metrics`, so metrics are not reachable through the Gateway.

On SIGTERM the service marks itself not ready, stops accepting new connections on both ports and waits up to 10 seconds for open requests and for spans to be flushed.

## Telemetry

In the full profile, the [observability stack](observability.md) in namespace `observability` collects this data: Prometheus scrapes the metrics, the OpenTelemetry Collector receives traces and reads logs from namespace `apps`, and Grafana shows them.

### Metrics

The pod has the annotations `prometheus.io/scrape: "true"`, `prometheus.io/port: "9090"` and `prometheus.io/path: /metrics`. The Service also exposes port 9090 under the name `metrics`.

### Tracing

Tracing is off by default. Two chart values turn it on:

| Value | Default | Effect |
| --- | --- | --- |
| `telemetry.configMap` | `""` | The container gets every key of that ConfigMap as an environment variable, through `envFrom` with `optional: true`. The pod starts when the ConfigMap does not exist |
| `telemetry.otlpEndpoint` | `""` | The container gets `OTEL_EXPORTER_OTLP_ENDPOINT` with that value. Use it to set the address directly |

On the platform, set the ConfigMap in the service's Application:

```yaml
telemetry:
  configMap: telemetry
```

The full profile creates the ConfigMap `telemetry` in namespace `apps` with `OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector.observability.svc:4318`. The core profile does not create it, so tracing stays off on the local cluster. See [observability](observability.md#data-flow).

The variables are read only when the container starts. A pod that started before the ConfigMap existed needs a restart. When both values set `OTEL_EXPORTER_OTLP_ENDPOINT`, `telemetry.otlpEndpoint` wins.

With the endpoint set, the service creates a tracer provider with the OTLP HTTP trace exporter, sets `service.name` and `service.version` on the resource, and starts a span for each request on the main port. Incoming W3C `traceparent` headers are continued. Spans are flushed on shutdown. Without the variable, nothing is exported.

The chart always sets `OTEL_SERVICE_NAME` to the service name.

### Logs

Logs are JSON lines on stdout with `service` and `version`. Each request on the main port writes one line with `method`, `route`, `code` and `duration_ms`. Probe requests to `/healthz` and `/readyz` are not logged. They are still counted in the metrics. When tracing is on, the line also has `trace_id` and `span_id`.

## Security defaults

- The image is a static binary on `gcr.io/distroless/static-debian13:nonroot`. It has no shell or package manager.
- Base images are pinned by digest.
- The container runs as user and group 65532 with `runAsNonRoot: true`. The chart sets the numeric ID, because the image sets the user by name and Kubernetes needs a number to check it.
- The seccomp profile is `RuntimeDefault`.
- The root filesystem is read-only, privilege escalation is off and all Linux capabilities are dropped.
- The ServiceAccount token is not mounted.
- CPU and memory requests and a memory limit are set.

## CI images

The [images workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/images.yml) picks up every service with a Dockerfile under `services`. No change to the workflow is needed for a new service.

- On pull requests it builds the image, generates an SPDX JSON SBOM and scans it. A critical finding fails the check.
- On `main` it does the same, then pushes the image to `ghcr.io/<owner>/platform-engineering/<name>:<commit SHA>`, signs it and attaches the SBOM as an attestation.

See [image supply chain](supply-chain.md) for permissions and how to verify an image.

## Image by digest

The chart has `image.digest`. When it is set, the image is `repository@digest` and `image.tag` is not used. Otherwise the image is `repository:tag`. Get the digest from the job summary of the images workflow, or with `docker buildx imagetools inspect`, see [image supply chain](supply-chain.md#verify-an-image).

## Policies

Pods in the `apps` namespace must pass the rules in [cluster policies](policies.md): labels, resource requests and limits, a version tag or digest, the platform registry and a signature from the images workflow. The chart defaults pass the label and resource rules.
