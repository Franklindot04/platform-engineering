# Add-ons

Argo CD installs the add-ons from the applications in [gitops/apps](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps), the core profile, the observability stack from [gitops/apps-full](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps-full), the full profile only, and metrics-server from [gitops/apps-kind](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/apps-kind), on kind clusters only. See [Argo CD](argocd.md#profiles). Versions are pinned in each application file.

Core profile:

| Application | Version | Namespace | What it does |
| --- | --- | --- | --- |
| [gateway-api-crds](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/gateway-api-crds.yaml) | Gateway API v1.7.0, standard channel | none | Adds the Gateway API resource types |
| [cert-manager](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/cert-manager.yaml) | chart v1.21.3 | `cert-manager` | Issues and renews TLS certificates |
| [traefik](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/traefik.yaml) | chart 43.0.0, Traefik v3.8.0 | `traefik` | Routes traffic into the cluster |
| [kyverno](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/kyverno.yaml) | chart 3.10.0 | `kyverno` | Admission policies, see [cluster policies](policies.md) |
| [policies](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/policies.yaml) | this repo | none | Kyverno policies from [policies](https://github.com/Franklindot04/platform-engineering/tree/main/policies) |
| [platform-config](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/platform-config.yaml) | this repo | several | Certificates, the Gateway and the HTTP to HTTPS redirect |

Kind clusters only, through `root-kind`, in addition to core. GKE runs its own metrics-server:

| Application | Version | Namespace | What it does |
| --- | --- | --- | --- |
| [metrics-server](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-kind/metrics-server.yaml) | chart 3.14.0 | `kube-system` | Serves CPU and memory use for `kubectl top` |

Full profile only, in addition to core:

| Application | Version | Namespace | What it does |
| --- | --- | --- | --- |
| [prometheus](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/prometheus.yaml) | chart 31.0.2, Prometheus v3.16.0 | `observability` | Metrics and alerts, see [observability](observability.md) |
| [loki](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/loki.yaml) | chart 21.6.5, Loki 3.7.11 | `observability` | Logs |
| [tempo](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/tempo.yaml) | chart 3.2.1, Tempo 3.1.1 | `observability` | Traces |
| [otel-collector](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/otel-collector.yaml) | chart 0.184.3, collector 0.166.0 | `observability` | Receives traces and reads container logs |
| [grafana](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/grafana.yaml) | chart 14.7.1 | `observability` | Dashboards |
| [observability-config](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps-full/observability-config.yaml) | this repo | `observability`, `apps` | Grafana dashboards and the ConfigMap `telemetry` from [observability](https://github.com/Franklindot04/platform-engineering/tree/main/observability) |

## Sync order

Argo CD syncs the applications in waves. Each wave waits until the one before it is healthy. `root`, `root-full` and `root-kind` each order their own children and sync in parallel. See [Argo CD](argocd.md#sync-waves).

`root`, core profile:

| Wave | Applications |
| --- | --- |
| -3 | `gateway-api-crds` |
| -2 | `cert-manager` |
| -1 | `traefik`, `kyverno` |
| 0 | `namespaces`, `policies` |
| 1 | `platform-config` |
| 2 | `hello`, see [service templates](templates.md) |

`root-full`, full profile only:

| Wave | Applications |
| --- | --- |
| 0 | `prometheus`, `loki`, `tempo` |
| 1 | `otel-collector`, `grafana` |
| 2 | `observability-config` |

`root-kind`, kind clusters only:

| Wave | Applications |
| --- | --- |
| 0 | `metrics-server` |

Inside `platform-config`, waves order the resources in [gitops/platform-config](https://github.com/Franklindot04/platform-engineering/tree/main/gitops/platform-config):

| Wave | Resources |
| --- | --- |
| 0 | ClusterIssuer `selfsigned` |
| 1 | Certificate `local-ca`, in namespace `cert-manager` |
| 2 | ClusterIssuer `local-ca` |
| 3 | Certificate `platform-wildcard`, in namespace `traefik` |
| 4 | Gateway `platform`, in namespace `traefik` |
| 5 | HTTPRoute `http-to-https`, in namespace `apps` |

## Routing

- Traefik listens on ports 8000 (`web`) and 8443 (`websecure`) in its pod. Host ports 80 and 443 on the node map to them.
- Gateway listener ports must match the Traefik ports, so the `platform` Gateway uses 8000 and 8443.
- The Gateway has two listeners for `*.platform.test`: `http` on 8000 and `https` on 8443. Both accept routes from namespaces with the label `app.kubernetes.io/part-of: platform-engineering`.
- Service routes attach to the `https` listener through `route.parentRef.sectionName` in the chart values. No service is served on the `http` listener.
- TLS uses the `platform-wildcard` certificate, signed by the local CA. Browsers and curl do not trust the local CA by default.
- The Traefik dashboard and the Traefik CRDs are not installed. Plain Ingress is enabled.

Plain HTTP on `*.platform.test` gets a 301 to HTTPS from the HTTPRoute `http-to-https` in [gitops/platform-config/http-redirect.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/platform-config/http-redirect.yaml). It attaches to the `http` listener and has no backend. It lives in namespace `apps`, because `traefik` does not have the label the listener asks for. The redirect sets no port, so the `Location` header points at the default HTTPS port 443.

## Test the route

Save the local CA certificate:

```bash
kubectl get secret local-ca -n cert-manager --context kind-platform -o jsonpath='{.data.ca\.crt}' | base64 -d > /tmp/platform-ca.crt
```

Call the hello service:

```bash
curl --cacert /tmp/platform-ca.crt --resolve hello.platform.test:443:127.0.0.1 https://hello.platform.test
```

Check resource use:

```bash
kubectl top nodes --context kind-platform
```
