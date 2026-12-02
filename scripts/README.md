# scripts

- [check-links.py](check-links.py): checks that every relative link in the Markdown files points to an existing path. It runs as part of the checks in pre-commit.
- [cluster-up.sh](cluster-up.sh): creates the local kind cluster and prints its nodes. If the cluster exists, it prints that and exits.
- [cluster-down.sh](cluster-down.sh): deletes the local kind cluster. If there is no cluster, it prints that and exits.
- [argocd-bootstrap.sh](argocd-bootstrap.sh): installs Argo CD on the local cluster and applies the root application. Takes an optional branch, default `main`. See [Argo CD](../docs/argocd.md).

See [local setup](../docs/local-setup.md) for the tools the cluster scripts need. The bootstrap script needs kubectl and helm.
