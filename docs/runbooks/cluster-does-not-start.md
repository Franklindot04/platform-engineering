# Cluster does not start

The local kind cluster `platform` does not come up, or kubectl cannot reach it. See [local setup](../local-setup.md) for how the cluster is built.

## Symptoms

- `scripts/cluster-up.sh` exits with an error from `kind create cluster`.
- The error names port 80 or 443, for example `address already in use` or `port is already allocated`.
- kind stops at `Ensuring node image` or reports that it cannot pull `kindest/node`.
- kind stops at `Starting control-plane` or `Waiting ≤ 2m0s for control-plane = Ready`, then fails.
- The script succeeded, but `kubectl` fails with `connection refused`, `no such host`, or `context was not found`.

## Likely causes

1. Another process holds port 80 or 443 on 127.0.0.1. `platform/kind-config.yaml` maps both host ports to the node, so kind cannot create the node.
2. kubectl still points at a context that is gone. `scripts/cloud-down.sh` deletes the context `gke-platform` and `scripts/cluster-down.sh` deletes `kind-platform`. A plain `kubectl` call without `--context` then uses a missing or stale current context.
3. Docker Desktop has too little memory or CPU assigned. The node starts, but the API server, etcd or the kubelet are killed or too slow, so the control plane never becomes Ready.
4. The node image does not pull. The image in `platform/kind-config.yaml` is pinned by digest. A network or proxy problem, or a digest that does not match the tag, stops the pull.
5. The control plane never goes Ready for another reason, such as a partial node container left from an earlier failed run.

## Checks

Docker is running:

```bash
docker info
```

What holds the ports. Without `sudo`, `lsof` lists only your own processes:

```bash
lsof -nP -iTCP:80 -sTCP:LISTEN
```

```bash
lsof -nP -iTCP:443 -sTCP:LISTEN
```

Whether the cluster and its node container exist:

```bash
kind get clusters
```

```bash
docker ps -a --filter name=platform-control-plane
```

The current context and the contexts kubectl knows:

```bash
kubectl config current-context
```

```bash
kubectl config get-contexts
```

The resources Docker can give the node, CPUs and memory in bytes:

```bash
docker info --format '{{.NCPU}} {{.MemTotal}}'
```

The node image the config asks for, and whether it pulls:

```bash
grep 'image:' platform/kind-config.yaml
```

```bash
docker pull kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5
```

If the node container exists but the control plane is not Ready, look at the node and its logs:

```bash
docker logs platform-control-plane
```

```bash
kind export logs --name platform /tmp/kind-platform-logs
```

The kubelet log is under `platform-control-plane/kubelet.log` in that folder.

## Fix

- **Port in use**: stop the process that holds the port, then run `scripts/cluster-down.sh` to remove anything left from the failed run, and `scripts/cluster-up.sh` again. The ports stay bound to 127.0.0.1, so do not change the mapping to work around another process.
- **Stale context**: point kubectl at the local cluster:

  ```bash
  kubectl config use-context kind-platform
  ```

  If `kind-platform` is missing but the cluster exists, write the context again:

  ```bash
  kind export kubeconfig --name platform
  ```

- **Too few resources**: in Docker Desktop, open Settings, Resources, and give Docker more memory and CPU. Apply and restart, then run `scripts/cluster-down.sh` and `scripts/cluster-up.sh`. See [resources](../local-setup.md#resources).
- **Node image does not pull**: fix network or proxy access to Docker Hub and run the `docker pull` above until it succeeds. If the image line was changed, take the image and digest for the installed kind version from the kind release notes, see [change the Kubernetes version](../local-setup.md#change-the-kubernetes-version).
- **Control plane not Ready**: read the kubelet log for the first error. Then delete and create the cluster:

  ```bash
  scripts/cluster-down.sh
  ```

  ```bash
  scripts/cluster-up.sh
  ```

## Prevention

- Pass `--context kind-platform` or `--context gke-platform` on every `kubectl` and `helm` call, as the docs and scripts do. The current context then does not matter.
- Run `scripts/cluster-down.sh` when you stop working locally, so the next start does not find a half-created node.
- Keep the kind version and the node image together: change both, as in [change the Kubernetes version](../local-setup.md#change-the-kubernetes-version).
- Run only the core profile locally. The full profile is meant for the cloud cluster, see [ADR 0007](../adr/0007-cluster-profiles.md).
