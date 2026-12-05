# scripts

- [check-links.py](check-links.py): checks that every relative link in the Markdown files points to an existing path. It runs as part of the checks in pre-commit.
- [cluster-up.sh](cluster-up.sh): creates the local kind cluster and prints its nodes. If the cluster exists, it prints that and exits.
- [cluster-down.sh](cluster-down.sh): deletes the local kind cluster. If there is no cluster, it prints that and exits.
- [argocd-bootstrap.sh](argocd-bootstrap.sh): installs Argo CD on the local cluster and applies the root application. Takes `--profile core|full`, default `core`, and an optional branch, default `main`. With `full` it also applies `root-full`, waits for the ConfigMap `telemetry` in `apps` and restarts the deployments there. See [Argo CD](../docs/argocd.md#profiles).
- [new-service.sh](new-service.sh): creates `services/<name>` from the Go service template. See [service templates](../docs/templates.md).
- [load-image.sh](load-image.sh): builds the image for `services/<name>`, loads it into the kind cluster and restarts the deployment in the given namespace, default `dev`, if it exists. Local images are not signed, so namespaces with the platform label reject them. See [service templates](../docs/templates.md#build-and-load-the-image).

See [local setup](../docs/local-setup.md) for the tools the cluster scripts need. The bootstrap script needs kubectl and helm. The image load script needs docker and kind, and kubectl to restart a deployment. The new service script needs only bash and standard tools.
