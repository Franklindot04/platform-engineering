# scripts

- [check-links.py](check-links.py): checks that every relative link in the Markdown files points to an existing path. It runs as part of the checks in pre-commit.
- [cluster-up.sh](cluster-up.sh): creates the local kind cluster and prints its nodes. If the cluster exists, it prints that and exits.
- [cluster-down.sh](cluster-down.sh): deletes the local kind cluster. If there is no cluster, it prints that and exits.

See [local setup](../docs/local-setup.md) for the tools the cluster scripts need.
