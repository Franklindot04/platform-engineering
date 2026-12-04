# go-service

A Go HTTP service with health checks, Prometheus metrics, JSON logs, a container image and a Helm chart. It comes from the Go service template in [templates](../../templates). `docs/templates.md` in the repo root describes how to build and deploy it.

## Contents

| Path | What it is |
| --- | --- |
| `main.go` | HTTP server, handlers, metrics middleware and graceful shutdown |
| `main_test.go` | Handler and metrics tests |
| `go.mod`, `go.sum` | Go module. The only direct dependency is `github.com/prometheus/client_golang` |
| `Dockerfile` | Two-stage build: a static binary on a distroless base image, run as a non-root user |
| `.dockerignore` | Sends only the Go files and module files to the image build |
| `chart` | Helm chart: ServiceAccount, Deployment, Service and HTTPRoute |

## Endpoints

| Path | Response |
| --- | --- |
| `GET /` | JSON with the service name and version |
| `GET /healthz` | 200 while the process runs |
| `GET /readyz` | 200 when ready, 503 after shutdown starts |
| `GET /metrics` | Prometheus metrics |

The middleware records `http_requests_total` and `http_request_duration_seconds`, labelled by method, route and status code. Paths that match no route use the route label `unmatched`.

## Configuration

| Variable | Default | Use |
| --- | --- | --- |
| `PORT` | `8080` | Port the server listens on |
| `SERVICE_NAME` | `go-service` | Name in the `/` response and in the logs |

The version comes from the build: `-ldflags "-X main.version=<version>"`. Without it, the version is `dev`.

On SIGTERM or SIGINT, `/readyz` returns 503 and the server stops accepting new connections. It waits up to 10 seconds for open requests to finish.

## Run and test

```bash
go run .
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

The script copies the template to `services/<name>` and sets the name in the module path, the chart name, the `SERVICE_NAME` default, the route hostname and this README.
