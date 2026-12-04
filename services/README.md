# services

Services created from the templates in [templates](../templates). Each folder is a Go module with a Dockerfile and a Helm chart.

- [hello](hello): the first service, created with `scripts/new-service.sh hello`. Deployed by [gitops/apps/hello.yaml](../gitops/apps/hello.yaml).

See [service templates](../docs/templates.md) for how to add, build and deploy a service.
