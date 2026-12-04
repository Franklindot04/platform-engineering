# Add-ons

Argo CD installs the add-ons from the applications in [gitops/apps](../gitops/apps). Versions are pinned in each application file.

| Application | Version | Namespace | What it does |
| --- | --- | --- | --- |
| [gateway-api-crds](../gitops/apps/gateway-api-crds.yaml) | Gateway API v1.7.0, standard channel | none | Adds the Gateway API resource types |
| [cert-manager](../gitops/apps/cert-manager.yaml) | chart v1.21.3 | `cert-manager` | Issues and renews TLS certificates |
| [traefik](../gitops/apps/traefik.yaml) | chart 43.0.0, Traefik v3.8.0 | `traefik` | Routes traffic into the cluster |
| [metrics-server](../gitops/apps/metrics-server.yaml) | chart 3.14.0 | `kube-system` | Serves CPU and memory use for `kubectl top` |
| [kyverno](../gitops/apps/kyverno.yaml) | chart 3.10.0 | `kyverno` | Admission policies, see [cluster policies](policies.md) |
| [policies](../gitops/apps/policies.yaml) | this repo | none | Kyverno policies from [policies](../policies) |
| [platform-config](../gitops/apps/platform-config.yaml) | this repo | several | Certificates and the Gateway |

## Sync order

Argo CD syncs the applications in waves. Each wave waits until the one before it is healthy. See [Argo CD](argocd.md#sync-waves).

| Wave | Applications |
| --- | --- |
| -3 | `gateway-api-crds` |
| -2 | `cert-manager` |
| -1 | `traefik`, `kyverno` |
| 0 | `metrics-server`, `namespaces`, `policies` |
| 1 | `platform-config` |
| 2 | `hello`, see [service templates](templates.md) |

Inside `platform-config`, waves order the resources in [gitops/platform-config](../gitops/platform-config):

| Wave | Resources |
| --- | --- |
| 0 | ClusterIssuer `selfsigned` |
| 1 | Certificate `local-ca`, in namespace `cert-manager` |
| 2 | ClusterIssuer `local-ca` |
| 3 | Certificate `platform-wildcard`, in namespace `traefik` |
| 4 | Gateway `platform`, in namespace `traefik` |

## Routing

- Traefik listens on ports 8000 (`web`) and 8443 (`websecure`) in its pod. Host ports 80 and 443 on the node map to them.
- Gateway listener ports must match the Traefik ports, so the `platform` Gateway uses 8000 and 8443.
- The Gateway accepts routes for `*.platform.test` from namespaces with the label `app.kubernetes.io/part-of: platform-engineering`.
- TLS uses the `platform-wildcard` certificate, signed by the local CA. Browsers and curl do not trust the local CA by default.
- The Traefik dashboard and the Traefik CRDs are not installed. Plain Ingress is enabled.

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
