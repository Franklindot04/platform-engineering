# Local setup

The platform runs on a local kind cluster. The cluster config is [platform/kind-config.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/platform/kind-config.yaml).

## Tools

| Tool | Version in use |
| --- | --- |
| kind | v0.33.0 |
| kubectl | v1.36.1 |
| helm | v4.1.4 |
| Docker Desktop | Docker 29.9.2 |

Install kind and helm with Homebrew. Homebrew installs its current versions, which can be newer than the ones listed.

```bash
brew install kind helm
```

Install Docker Desktop with its own installer. kubectl is included with Docker Desktop; `brew install kubectl` installs a separate copy if needed.

The cluster scripts use kind, kubectl and docker. They do not use helm.

## Resources

Docker Desktop needs at least 6 GB of memory. One node runs both the control plane and workloads to keep memory use low.

The local cluster runs the core profile: add-ons, policies and services, without the observability stack. The stack needs more memory than the local cluster has and runs in the full profile only. See [Argo CD](argocd.md#profiles) and [ADR 0007](adr/0007-cluster-profiles.md).

## Create the cluster

Start Docker Desktop, then run:

```bash
scripts/cluster-up.sh
```

If the cluster already exists, the script prints that and changes nothing.

The kubectl context is `kind-platform`:

```bash
kubectl get nodes --context kind-platform
```

Next step: install Argo CD with the core profile, the default. See [Argo CD](argocd.md).

## Remove the cluster

```bash
scripts/cluster-down.sh
```

If there is no cluster, the script prints that there is nothing to delete.

## Ports

Ports 80 and 443 are bound to 127.0.0.1 only, so the cluster is not reachable from other machines.

If either port is in use, cluster creation fails. Find the process that holds the port:

```bash
lsof -nP -iTCP:80 -sTCP:LISTEN
```

```bash
lsof -nP -iTCP:443 -sTCP:LISTEN
```

Without `sudo`, `lsof` lists only your own processes.

## Add worker nodes

Add one entry per worker at the end of the `nodes` list in `platform/kind-config.yaml`, with the same image as the control plane:

```yaml
  - role: worker
    image: kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5
```

Remove the cluster and create it again to apply the change. Each node uses more memory. With worker nodes, kind keeps the control plane taint, so ordinary workloads run on the workers only.

## Change the Kubernetes version

The node image is pinned by digest. To change the Kubernetes version, take the image and digest from the kind release notes for the installed kind version. Update every `image` line in `platform/kind-config.yaml`, then remove the cluster and create it again.
