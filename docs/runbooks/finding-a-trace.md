# Finding a trace

You need the trace of one request to a service in `apps`, and the Tempo search does not show it. Traces, logs and Grafana run in the full profile only, so these steps are for the cloud cluster. See [observability](../observability.md) for the stack.

The commands use the context `gke-platform`.

## Symptoms

- The Tempo search in Explore, or the **Recent traces** panel on the **Services** dashboard, lists mostly `GET /healthz` and `GET /readyz` traces.
- The trace of the request you made is not in the list.
- A log line in Loki has no `trace_id` field, so it has no **Open trace** link.
- **Open trace** opens an empty result.

## Likely causes

1. Health-probe traces crowd out the search. The kubelet calls `/healthz` and `/readyz` every few seconds. The service writes no log line for them, but each call still creates a trace. The **Recent traces** panel shows 20 traces, so probes fill it.
2. The search starts in Tempo instead of from the request's log line. Each request on the main port writes one log line with its `trace_id`, which leads straight to the trace.
3. Tracing is off in the pod, so log lines have no `trace_id`. The pod reads `OTEL_EXPORTER_OTLP_ENDPOINT` from the ConfigMap `telemetry` only when it starts. The ConfigMap is missing, or the pod started before it existed, or the service's Application does not set `telemetry.configMap: telemetry`.
4. The trace is gone or not stored yet. Tempo and Loki keep data for 24 hours on local storage with no persistent volume, so a restart of their pods, or a reclaimed Spot node, loses it. Spans are sent in batches, so a trace can take a few seconds to show.
5. The collector is not running, so neither logs nor traces arrive.

## Checks

Open Grafana as in [open the UIs](../observability.md#open-the-uis), with `--context gke-platform`.

Start from the log line. In Explore, choose the Loki data source and run:

```logql
{k8s_namespace_name="apps"} | json | service = "hello"
```

Narrow it to the request, for example by route, status code, or lines that have a trace ID:

```logql
{k8s_namespace_name="apps"} | json | service = "hello" | route = "/" | trace_id != ""
```

```logql
{k8s_namespace_name="apps"} | json | service = "hello" | code >= 500
```

Open the line and select **Open trace** next to `trace_id`. It opens the trace in Tempo.

To search Tempo directly, choose the Tempo data source and use TraceQL. Leave out the probes with the `http.route` attribute that the service sets on each span:

```traceql
{resource.service.name="hello" && span.http.route != "/healthz" && span.http.route != "/readyz"}
```

Or ask for one route only:

```traceql
{resource.service.name="hello" && span.http.route = "/"}
```

From a span, **Logs for this span** runs this Loki query with the trace ID:

```logql
{k8s_namespace_name="apps"} |= "<trace id>"
```

When a log line has no `trace_id`, check the ConfigMap and the pod:

```bash
kubectl get configmap telemetry -n apps --context gke-platform -o jsonpath='{.metadata.creationTimestamp} {.data.OTEL_EXPORTER_OTLP_ENDPOINT}{"\n"}'
```

```bash
kubectl get pods -n apps --context gke-platform -l app.kubernetes.io/name=hello -o jsonpath='{range .items[*]}{.metadata.name} {.status.startTime}{"\n"}{end}'
```

A pod that started before the ConfigMap was created has tracing off. Check that the deployment reads the ConfigMap:

```bash
kubectl get deployment hello -n apps --context gke-platform -o jsonpath='{.spec.template.spec.containers[0].envFrom}{"\n"}'
```

Check the last log lines of the service for `trace_id`:

```bash
kubectl logs deployment/hello -n apps --context gke-platform --tail=5
```

Check the collector, Tempo and Loki pods, and how long they have run:

```bash
kubectl get pods -n observability --context gke-platform
```

## Fix

- **Probe traces**: start from the log line in Loki, or use the TraceQL query that leaves out `/healthz` and `/readyz`.
- **Tracing off**: if the ConfigMap is missing, check that the `observability-config` application is synced, see the runbook [Argo CD sync failure](argocd-sync-failure.md). If the pod is older than the ConfigMap, restart it:

  ```bash
  kubectl rollout restart deployment/hello -n apps --context gke-platform
  ```

  If the deployment has no `envFrom`, add `telemetry.configMap: telemetry` to the service's Application, as `gitops/apps/hello.yaml` does.
- **Trace gone**: send the request again and search within a few minutes. Data from before a restart of Tempo, Loki or the node is lost.
- **Collector not running**: read its logs and the sync status of the `otel-collector` application.

## Prevention

- Bootstrap the cloud cluster with `scripts/argocd-bootstrap.sh --context gke-platform --profile full`. It waits for the ConfigMap `telemetry` and restarts the deployments in `apps`, so they start with tracing on.
- Give every service Application `telemetry.configMap: telemetry`, as the example in [deploy through GitOps](../templates.md#deploy-through-gitops) does.
- Look for a trace in the same session you made the request. Nothing is kept between sessions.
- Probe spans are not filtered today. If they become a problem, dropping them in the collector is an option, as a change to `gitops/apps-full/otel-collector.yaml`.
