# Architecture

Three views of the platform: the local cluster with the core profile, what the cloud cluster adds with the full profile, and the path a change takes from a pull request to a running pod. The guides linked under each diagram have the details.

## Local cluster, core profile

```mermaid
flowchart LR
    dev["Developer on 127.0.0.1"]
    repo["GitHub repository, main"]
    ghcr["ghcr.io platform registry"]

    subgraph kind["kind cluster platform, one node"]
        subgraph argocd["namespace argocd"]
            root["Argo CD root"]
            rootkind["Argo CD root-kind"]
        end
        subgraph traefikns["namespace traefik"]
            traefik["Traefik, ports 8000 and 8443"]
            gateway["Gateway platform, listeners http and https"]
        end
        subgraph certns["namespace cert-manager"]
            certmanager["cert-manager"]
            ca["local CA"]
        end
        subgraph kyvernons["namespace kyverno"]
            kyverno["Kyverno admission controller"]
        end
        subgraph apps["namespace apps, platform label"]
            redirect["HTTPRoute http-to-https"]
            route["HTTPRoute hello"]
            hello["hello pods"]
        end
        metrics["metrics-server"]
    end

    repo -->|gitops/apps| root
    repo -->|gitops/apps-kind| rootkind
    root -->|"waves -3 to 2"| certmanager
    root --> traefik
    root --> kyverno
    root --> gateway
    root --> hello
    rootkind --> metrics
    certmanager --> ca
    ca -->|"wildcard certificate"| gateway
    dev -->|"host ports 80 and 443"| traefik
    traefik --> gateway
    gateway -->|http| redirect
    gateway -->|https| route
    route --> hello
    kyverno -.->|"checks pods"| hello
    ghcr -->|"signed image by digest"| hello
```

The local cluster is a single kind node. Argo CD syncs `root` from `gitops/apps` in waves: the Gateway API CRDs, cert-manager, Traefik and Kyverno, then the namespaces and policies, then the certificates and the Gateway, then the services. `root-kind` adds metrics-server. Traffic from 127.0.0.1 reaches Traefik through the node's host ports. The `platform` Gateway serves `*.platform.test` over HTTPS with a wildcard certificate from the local CA, and redirects plain HTTP to HTTPS. Kyverno checks every pod in `apps` at admission. See [Argo CD](argocd.md), [add-ons](addons.md) and [cluster policies](policies.md).

## Cloud additions, full profile

```mermaid
flowchart LR
    dev["Developer, kubectl port-forward on 127.0.0.1"]
    tf["scripts/cloud-up.sh and cloud-down.sh, Terraform"]

    subgraph gke["GKE session cluster platform, one Spot node"]
        core["Core profile, as on kind, without root-kind"]
        rootfull["Argo CD root-full"]
        subgraph obs["namespace observability"]
            collector["OpenTelemetry Collector, on each node"]
            prometheus["Prometheus"]
            alertmanager["Alertmanager, receiver null"]
            ksm["kube-state-metrics"]
            loki["Loki"]
            tempo["Tempo"]
            grafana["Grafana"]
        end
        subgraph apps["namespace apps"]
            hello["hello pods"]
            telemetry["ConfigMap telemetry"]
        end
    end

    tf --> gke
    rootfull --> collector
    rootfull --> prometheus
    rootfull --> loki
    rootfull --> tempo
    rootfull --> grafana
    rootfull -->|observability-config| telemetry
    telemetry -.->|"collector address"| hello
    hello -->|"OTLP HTTP traces"| collector
    hello -->|"container logs"| collector
    collector -->|"OTLP gRPC"| tempo
    collector -->|"OTLP HTTP"| loki
    prometheus -->|"scrapes port 9090"| hello
    prometheus --> ksm
    prometheus -->|alerts| alertmanager
    grafana --> prometheus
    grafana --> loki
    grafana --> tempo
    dev --> grafana
    dev --> core
```

The cloud cluster runs the same core profile, and `root-full` adds the observability stack in `observability`. The ConfigMap `telemetry` gives the services the collector address. Services send traces to the collector over OTLP HTTP, and the collector reads their container logs from the node. It sends traces to Tempo and logs to Loki. Prometheus scrapes the services and kube-state-metrics and sends alerts to Alertmanager, which notifies no one. Grafana reads all three stores. Everything is reached with `kubectl port-forward`. The cluster is created by `scripts/cloud-up.sh` and destroyed by `scripts/cloud-down.sh` in every session. See [cloud environment](cloud.md) and [observability](observability.md).

## Path of a change

```mermaid
flowchart TD
    pr["Pull request"]
    checks["Workflows: checks, services, policies, portal, observability, terraform, docs"]
    scan["images: build, Syft SBOM, Grype scan"]
    merge["Merge to main"]
    publish["images on main: build, SBOM, scan, push to ghcr.io"]
    sign["cosign sign and attest SBOM, keyless"]
    digest["Digest in the job summary"]
    gitops["Pull request: digest in gitops/apps/name.yaml"]
    sync["Argo CD root syncs the Application"]
    admission{"Kyverno admission in apps"}
    run["Pod runs"]
    deny["Denied, message names the policy"]

    pr --> checks
    pr --> scan
    checks --> merge
    scan --> merge
    merge --> publish
    publish --> sign
    sign --> digest
    digest --> gitops
    gitops --> sync
    sync --> admission
    admission -->|"registry, tag, labels, resources, signature pass"| run
    admission -->|"any rule fails"| deny
```

A pull request runs the checks for the paths it changes, and the images workflow builds and scans each image without pushing it. After the merge, the images workflow on `main` builds the image again, scans it, pushes it to GitHub Container Registry, signs it keyless with cosign and attaches the SBOM. The digest goes into the service's Application in `gitops/apps` through a second pull request. Argo CD syncs it, and Kyverno admits the pod only if every rule passes, including a signature from the images workflow on `main`. See [image supply chain](supply-chain.md), [service templates](templates.md#deploy-through-gitops) and [walkthrough](walkthrough.md).
