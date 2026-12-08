# go-service

A Go HTTP service with health checks, Prometheus metrics, optional OpenTelemetry tracing, JSON logs, a container image and a Helm chart. It comes from the Go service template in [templates](../../templates). `docs/templates.md` in the repo root describes how to build and deploy it.

## Contents

| Path | What it is |
| --- | --- |
| `main.go` | HTTP and metrics servers, handlers, metrics and log middleware, tracing setup and graceful shutdown |
| `main_test.go` | Handler, metrics, request log and tracing tests |
| `go.mod`, `go.sum` | Go module. Direct dependencies are `github.com/prometheus/client_golang` and the OpenTelemetry Go modules: API, SDK, OTLP HTTP trace exporter and `otelhttp` |
| `Dockerfile` | Two-stage build: a static binary on a distroless base image, run as a non-root user |
| `.dockerignore` | Sends only the Go files and module files to the image build |
| `chart` | Helm chart: ServiceAccount, Deployment, Service and HTTPRoute |

## Endpoints

Main port (`PORT`, default 8080):

| Path | Response |
| --- | --- |
| `GET /` | JSON with the service name and version |
| `GET /healthz` | 200 while the process runs |
| `GET /readyz` | 200 when ready, 503 after shutdown starts |

Metrics port (`METRICS_PORT`, default 9090):

| Path | Response |
| --- | --- |
| `GET /metrics` | Prometheus metrics |

The main port does not serve `/metrics` and returns 404 for it.

The middleware records `http_requests_total` and `http_request_duration_seconds`, labelled by method, route and status code. Paths that match no route use the route label `unmatched`. Requests to the metrics port are not counted.

## Logs

Logs are JSON lines on stdout. Every line has `service` and `version`. Each request on the main port writes one line with `msg` `request`, `method`, `route`, `code` and `duration_ms`. Requests to `/healthz` and `/readyz` are not logged, because the probes call them every few seconds. They are still counted in the metrics. When a span is active, the line also has `trace_id` and `span_id`, so a log line can be matched to its trace.

## Tracing

Tracing is off unless `OTEL_EXPORTER_OTLP_ENDPOINT` is set. When it is set, the service:

- creates a tracer provider that sends spans in batches to the endpoint with the OTLP HTTP exporter. The exporter adds `/v1/traces` to the endpoint.
- sets `service.name` from `SERVICE_NAME` and `service.version` from the build version on the resource
- wraps the main handler with `otelhttp`, which starts a span per request and reads W3C `traceparent` and `baggage` headers. The span name is the method and route, for example `GET /healthz`.
- flushes open spans on shutdown

When the variable is not set, no tracer provider is created and nothing is exported. Other `OTEL_*` variables, such as `OTEL_EXPORTER_OTLP_HEADERS` or `OTEL_TRACES_SAMPLER`, are read by the SDK.

## Configuration

| Variable | Default | Use |
| --- | --- | --- |
| `PORT` | `8080` | Port of the main server |
| `METRICS_PORT` | `9090` | Port of the metrics server |
| `SERVICE_NAME` | `go-service` | Name in the `/` response, in the logs and in `service.name` on spans |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | not set | OTLP HTTP endpoint for traces. Not set means tracing is off |

The version comes from the build: `-ldflags "-X main.version=<version>"`. Without it, the version is `dev`.

On SIGTERM or SIGINT, `/readyz` returns 503 and both servers stop accepting new connections. The service waits up to 10 seconds in total for open requests to finish and for spans to be flushed.

## Chart

The chart exposes both ports:

- container ports `http` (8080) and `metrics` (9090)
- Service ports `http` (80 to 8080) and `metrics` (9090). The HTTPRoute uses port 80 only.
- pod annotations `prometheus.io/scrape: "true"`, `prometheus.io/port: "9090"` and `prometheus.io/path: /metrics`

It always sets `OTEL_SERVICE_NAME` to the service name. Tracing is off by default. Two values turn it on:

- `telemetry.otlpEndpoint`: the container gets `OTEL_EXPORTER_OTLP_ENDPOINT` with that value.
- `telemetry.configMap`: the container gets every key of that ConfigMap as an environment variable, through `envFrom` with `optional: true`. The pod starts when the ConfigMap does not exist. The variables are read only when the container starts.

When both set `OTEL_EXPORTER_OTLP_ENDPOINT`, `telemetry.otlpEndpoint` wins.

On the platform, set `telemetry.configMap: telemetry` in the service's Application. The full profile creates the ConfigMap `telemetry` in namespace `apps` with the collector address. The core profile does not, so tracing stays off there. See `docs/observability.md` in the repo root.

## Run and test

```bash
go run .
curl localhost:8080/
curl localhost:9090/metrics
```

```bash
go vet ./...
go test ./...
```

## Start a new service

From the repo root:

```bash
scripts/new-service.sh <name>
```

The script copies the template to `services/<name>` and sets the name in the module path, the chart name, the `SERVICE_NAME` default, the route hostname, the catalog entry in `catalog-info.yaml` and this README. The developer portal creates the same service as a pull request, see `docs/portal.md` in the repo root.
