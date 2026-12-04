# services

Services created from the templates in [templates](../templates). Each folder is a Go module with a Dockerfile and a Helm chart.

- [hello](hello): the first service, created with `scripts/new-service.sh hello`. Deployed by [gitops/apps/hello.yaml](../gitops/apps/hello.yaml), from the signed image by digest.

See [service templates](../docs/templates.md) for how to add, build and deploy a service.

On `main`, the images workflow builds, scans, signs and publishes an image for every folder here that has a Dockerfile. See [image supply chain](../docs/supply-chain.md).

Pods in the `apps` namespace must pass the [cluster policies](../docs/policies.md).
