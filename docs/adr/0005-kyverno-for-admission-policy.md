# 0005: Kyverno for admission policy

## Status

Accepted

## Context

The platform needs admission rules for workloads: required labels, resource requests and limits, pinned image tags and a single image registry. It also needs to check that images are signed by the images workflow before they run.

## Decision

Use Kyverno, with its CEL-based ValidatingPolicy and ImageValidatingPolicy kinds.

Options compared:

- Gatekeeper: policies in Rego. Image signature checks need an external data provider, which is one more component to run.
- ValidatingAdmissionPolicy, built into Kubernetes: CEL rules with no extra controller, but no image signature verification.
- Kyverno: CEL rules and keyless cosign verification in one controller.

## Consequences

- One more controller runs in the cluster, and its webhook is on the path of every pod create and update in matched namespaces.
- Policies are Kubernetes resources, synced by Argo CD like everything else, and tested with the Kyverno CLI in CI.
- The rules apply only to namespaces with the label `app.kubernetes.io/part-of: platform-engineering`. Other namespaces are not checked.
- Exceptions are PolicyException resources in namespace `kyverno`, added through pull requests.
