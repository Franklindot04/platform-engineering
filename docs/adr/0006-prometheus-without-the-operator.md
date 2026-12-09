# 0006: Prometheus without the operator

## Status

Accepted

## Context

The platform needs metrics, alerts, logs, traces and dashboards for the services made from the Go service template. The cluster is a single kind node. Docker Desktop has at least 6 GB of memory for the whole cluster, and Argo CD, Kyverno, Traefik and cert-manager already run on it.

The common choice is kube-prometheus-stack, which installs the Prometheus Operator. The operator adds about ten CRDs, such as ServiceMonitor, PodMonitor, PrometheusRule and Alertmanager. Every CRD adds to the memory the API server and Argo CD use, because both keep the schema and watch the resources. Kyverno already adds large CRDs to this cluster.

The template already marks its pods with `prometheus.io/scrape`, `prometheus.io/port` and `prometheus.io/path`.

## Decision

Use the plain `prometheus` chart from prometheus-community, not the operator.

- Prometheus finds targets through the chart's `kubernetes-pods` scrape job, which reads the `prometheus.io` pod annotations.
- Alert rules are a file in the chart values, `serverFiles` `alerting_rules.yml`, in [gitops/apps-full/prometheus.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/prometheus.yaml).
- Grafana, Loki and Tempo come from the Grafana community charts. The OpenTelemetry Collector comes from the OpenTelemetry chart.

Options compared:

- kube-prometheus-stack: operator, CRDs, default rules and dashboards for the cluster. More memory and more resources than this cluster needs.
- Plain prometheus chart: one server with a config file, no CRDs. Targets come from annotations, rules from files.
- A hosted service: no cluster memory, but data leaves the cluster and the setup needs an account. It does not fit [local cluster first](0001-local-cluster-first.md).

## Consequences

- No ServiceMonitor, PodMonitor or PrometheusRule resources. A service opts in with pod annotations. Charts that ship only ServiceMonitors are not scraped unless a scrape job is added to the values.
- All alert rules are in one file in the prometheus application. A change to them is a change to that file.
- Rules are checked and unit tested with `promtool` in CI, see the [observability workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/observability.yml).
- The stack has no cluster dashboards or default cluster alerts. Only the service alerts in this repo exist.
- Moving to the operator later means converting the annotations to PodMonitors and the rules file to PrometheusRule resources.
