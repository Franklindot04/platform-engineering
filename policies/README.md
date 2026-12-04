# policies

Kyverno policies for pods in namespaces with the label `app.kubernetes.io/part-of: platform-engineering`. The `policies` application applies the YAML files in this folder and in `exceptions`.

- [require-labels.yaml](require-labels.yaml)
- [require-resources.yaml](require-resources.yaml)
- [disallow-latest-tag.yaml](disallow-latest-tag.yaml)
- [restrict-image-registries.yaml](restrict-image-registries.yaml)
- [verify-image-signatures.yaml](verify-image-signatures.yaml)
- [exceptions](exceptions): PolicyException resources, added through reviewed pull requests.
- [tests](tests): Kyverno CLI tests. Not applied to the cluster.

See [cluster policies](../docs/policies.md).
