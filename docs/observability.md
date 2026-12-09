# Observability

Metrics, alerts, logs, traces and dashboards for services in namespace `apps`. Argo CD installs the stack into namespace `observability` from the applications in [gitops/apps-full](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps-full). The decision to run Prometheus without the operator is in [ADR 0006](adr/0006-prometheus-without-the-operator.md).

The stack runs in the full profile only. The local kind cluster runs the core profile, so it has no metrics, logs, traces, dashboards or alerts. The stack is checked on the cloud cluster planned in #11. See [Argo CD](argocd.md#profiles) and [ADR 0007](adr/0007-cluster-profiles.md).

## Components

| Application | Chart | App version | Sync wave | What it does |
| --- | --- | --- | --- | --- |
| [prometheus](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/prometheus.yaml) | prometheus-community/prometheus 31.0.2 | Prometheus v3.16.0 | 0 | Scrapes metrics, keeps 1 day, evaluates the alert rules. Includes Alertmanager and kube-state-metrics |
| [loki](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/loki.yaml) | grafana-community/loki 21.6.5 | Loki 3.7.11 | 0 | Stores logs for 24 hours, single binary, filesystem storage |
| [tempo](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/tempo.yaml) | grafana-community/tempo 3.2.1 | Tempo 3.1.1 | 0 | Stores traces for 24 hours, single binary, local storage. Receives OTLP on 4317 (gRPC) and 4318 (HTTP). The chart's default Jaeger receivers are also on but unused |
| [otel-collector](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/otel-collector.yaml) | open-telemetry/opentelemetry-collector 0.184.3 | collector 0.166.0, `otel/opentelemetry-collector-k8s` | 1 | Receives traces over OTLP and reads container logs, adds Kubernetes attributes, sends traces to Tempo and logs to Loki |
| [grafana](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/grafana.yaml) | grafana-community/grafana 14.7.1 | Grafana 13.3.2 | 1 | Dashboards and Explore, with Prometheus, Loki and Tempo as data sources |
| [observability-config](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/observability-config.yaml) | this repo, [observability](https://github.com/Franklindot04/platform-engineering/tree/main/observability) | none | 2 | Grafana dashboards as ConfigMaps, and the ConfigMap `telemetry` in namespace `apps` |

Nothing is stored on a persistent volume. Metrics, logs and traces are lost when a pod restarts. Node exporter and Pushgateway are not installed.

## Data flow

- **Metrics**: Prometheus scrapes every pod with the annotation `prometheus.io/scrape: "true"`, on the port and path in `prometheus.io/port` and `prometheus.io/path`. The [service template](templates.md#telemetry) sets them to port 9090 and `/metrics`. Pod labels become metric labels, so `app.kubernetes.io/name` becomes `app_kubernetes_io_name`. kube-state-metrics adds deployment state, such as available replicas.
- **Traces**: a service sends spans over OTLP HTTP to `http://otel-collector.observability.svc:4318`. The full profile writes this address to the ConfigMap `telemetry` in namespace `apps`, key `OTEL_EXPORTER_OTLP_ENDPOINT`, from [observability/kustomization.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/observability/kustomization.yaml). A service reads it when its chart sets `telemetry.configMap: telemetry`, as [gitops/apps/hello.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/hello.yaml) does for `hello`. In the core profile the ConfigMap does not exist, so tracing is off. The collector adds Kubernetes attributes and sends the spans to Tempo over OTLP gRPC.

  The service reads the address only when it starts. `scripts/argocd-bootstrap.sh --profile full` restarts the deployments in `apps` once the ConfigMap exists. A deployment that started before the ConfigMap existed needs a restart:

  ```bash
  kubectl rollout restart deployment/hello -n apps --context kind-platform
  ```
- **Logs**: the collector runs on every node and reads the container log files of pods in namespace `apps` only, from `/var/log/pods/apps_*`. It sends them to Loki's OTLP endpoint, `/otlp`. Loki stores the namespace, pod, container and deployment as labels, for example `k8s_namespace_name`.

## Why the namespace has no platform label

[gitops/namespaces/observability.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/namespaces/observability.yaml) does not set `app.kubernetes.io/part-of: platform-engineering`. The [cluster policies](policies.md) apply only to namespaces with that label. The stack would not pass them:

- The images come from Docker Hub, quay.io and registry.k8s.io, not the platform registry, and are not signed by the images workflow.
- The collector mounts host paths to read container logs.

Without the label, the Gateway also does not accept routes from this namespace. The UIs are reached with `kubectl port-forward`.

## Open the UIs

The commands below use the local context `kind-platform`. On another cluster, use its context. Each command forwards a port on 127.0.0.1 only. Run each in its own terminal.

Grafana:

```bash
kubectl port-forward svc/grafana -n observability --address 127.0.0.1 3000:80 --context kind-platform
```

Copy the Grafana admin password to the clipboard. The command does not print it. The chart generates the password and stores it in the Secret `grafana`.

```bash
kubectl -n observability get secret grafana --context kind-platform -o jsonpath='{.data.admin-password}' | base64 -d | pbcopy
```

Open <http://localhost:3000> and sign in as `admin`.

Prometheus:

```bash
kubectl port-forward svc/prometheus-server -n observability --address 127.0.0.1 9090:80 --context kind-platform
```

Open <http://localhost:9090>. The alert rules and their state are under Alerts.

Alertmanager:

```bash
kubectl port-forward svc/prometheus-alertmanager -n observability --address 127.0.0.1 9093:9093 --context kind-platform
```

Open <http://localhost:9093>.

## Find a trace and its logs

1. Send a few requests to the service, for example `hello`. See [add-ons](addons.md#test-the-route) for the CA file.

   ```bash
   curl --cacert /tmp/platform-ca.crt --resolve hello.platform.test:443:127.0.0.1 https://hello.platform.test
   ```

2. In Grafana, open the **Services** dashboard and select the service. The **Logs** panel shows its log lines from Loki. A line with a `trace_id` field has an **Open trace** link to Tempo.
3. The **Recent traces** panel lists traces from Tempo for the service. Select a trace ID to open it.
4. In a trace, open a span and select **Logs for this span**. Grafana queries Loki for lines in namespace `apps` that contain the trace ID.

In Explore, the Tempo data source searches by service name, span name or TraceQL, for example `{resource.service.name="hello"}`.

The service writes no log line for `/healthz` and `/readyz`, but the probes still create spans.

## Dashboards

The Grafana sidecar loads every ConfigMap in namespace `observability` with the label `grafana_dashboard: "1"`. [observability/kustomization.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/observability/kustomization.yaml) generates one from each file in [observability/dashboards](https://github.com/Franklindot04/platform-engineering/tree/main/observability/dashboards). The kustomization sets no namespace for the whole folder: each generator sets its own, so the dashboards go to `observability` and the ConfigMap `telemetry` goes to `apps`.

To add a dashboard:

1. Export it from Grafana as JSON. Use the data source UIDs `prometheus`, `loki` and `tempo`.
2. Save it under `observability/dashboards`.
3. Add it to the `configMapGenerator` in `observability/kustomization.yaml`, with `namespace: observability` and the label `grafana_dashboard: "1"` under `options`, like `dashboard-services`.

The **Services** dashboard shows, for one service: request rate by route and code, the 5xx share, p50, p95 and p99 latency, ready replicas, logs and recent traces.

## Alerts

The rules are in `serverFiles` `alerting_rules.yml` in [gitops/apps-full/prometheus.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/prometheus.yaml). Each alert is per service, by `app_kubernetes_io_name`, for services in namespace `apps`.

| Alert | Condition | For | Severity |
| --- | --- | --- | --- |
| `ServiceUnavailable` | The deployment has no available replicas | 2m | critical |
| `ServiceHighErrorRate` | More than 5% of requests over 5 minutes returned 5xx | 5m | warning |
| `ServiceHighLatency` | p95 of `http_request_duration_seconds` over 5 minutes is above 300ms | 10m | warning |

Alertmanager has a single receiver, `null`, so no notifications leave the cluster. Firing alerts show in the Prometheus and Alertmanager UIs.

### Tests

[observability/tests/alerts-test.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/observability/tests/alerts-test.yaml) holds `promtool` unit tests: one case where each alert fires and one where it does not. The [observability workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/observability.yml) runs them on pull requests and on `main` when `observability`, the prometheus application or the workflow changes. It also checks that every dashboard file is valid JSON.

To run the tests locally with `promtool` and `yq`:

```bash
yq '.spec.source.helm.valuesObject.serverFiles."alerting_rules.yml"' gitops/apps-full/prometheus.yaml > observability/tests/alerting_rules.yml
promtool check rules observability/tests/alerting_rules.yml
promtool test rules observability/tests/alerts-test.yaml
```

The extracted `alerting_rules.yml` is ignored by git.

## Memory

Every container in the stack sets a memory request and a memory limit, except the config reload sidecars that the prometheus chart adds. Together they request 960Mi and are limited to 2496Mi:

| Container | Request | Limit |
| --- | --- | --- |
| Prometheus server | 256Mi | 512Mi |
| Alertmanager | 32Mi | 64Mi |
| kube-state-metrics | 32Mi | 128Mi |
| Loki | 192Mi | 512Mi |
| Tempo | 128Mi | 512Mi |
| OpenTelemetry Collector, per node | 128Mi | 256Mi |
| Grafana | 128Mi | 384Mi |
| Grafana dashboard sidecar | 64Mi | 128Mi |

This is on top of the core profile. The local kind cluster does not have the memory for both, so it runs core only, see [ADR 0007](adr/0007-cluster-profiles.md). A cluster for the full profile needs room for the core profile plus these limits.
