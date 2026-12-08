# scripts

- [check-links.py](check-links.py): checks that every relative link in the Markdown files points to an existing path. It runs as part of the checks in pre-commit.
- [cluster-up.sh](cluster-up.sh): creates the local kind cluster and prints its nodes. If the cluster exists, it prints that and exits.
- [cluster-down.sh](cluster-down.sh): deletes the local kind cluster. If there is no cluster, it prints that and exits.
- [argocd-bootstrap.sh](argocd-bootstrap.sh): installs Argo CD and applies the root applications. Takes `--context NAME`, default `kind-platform`, `--profile core|full`, default `core`, and an optional branch, default `main`. A `kind-` context also gets `root-kind`. With `full` it also applies `root-full`, waits for the ConfigMap `telemetry` in `apps` and restarts the deployments there. See [Argo CD](../docs/argocd.md#profiles).
- [cloud-up.sh](cloud-up.sh): creates the GKE session cluster from `infrastructure/cluster`, sets the kube context `gke-platform` and waits for the node. See [cloud environment](../docs/cloud.md#sessions).
- [cloud-down.sh](cloud-down.sh): destroys the session cluster, deletes the context `gke-platform` and counts what is left in the project. Exits 1 if anything is left. It never destroys `infrastructure/bootstrap`.
- [new-service.sh](new-service.sh): creates `services/<name>` from the Go service template. See [service templates](../docs/templates.md).
- [portal-token.sh](portal-token.sh): asks for a GitHub token without showing it and writes it to `portal/.env` with mode 600. Refuses an empty value. See [developer portal](../docs/portal.md#create-a-github-token).
- [portal-start.sh](portal-start.sh): loads `portal/.env` if it exists, starts the portal backend on port 7007, waits up to 120 seconds for it to answer, then starts the app on port 3000. Stops the backend on Ctrl+C, an error or exit. See [developer portal](../docs/portal.md#start-the-portal).
- [load-image.sh](load-image.sh): builds the image for `services/<name>`, loads it into the kind cluster and restarts the deployment in the given namespace, default `dev`, if it exists. Local images are not signed, so namespaces with the platform label reject them. See [service templates](../docs/templates.md#build-and-load-the-image).

See [local setup](../docs/local-setup.md) for the tools the cluster scripts need. The bootstrap script needs kubectl and helm. The cloud scripts need gcloud, terraform and kubectl, and `cloud-up.sh` also needs `gke-gcloud-auth-plugin`. The image load script needs docker and kind, and kubectl to restart a deployment. The new service script needs only bash and standard tools. The portal scripts need Node 24 and yarn through corepack.
