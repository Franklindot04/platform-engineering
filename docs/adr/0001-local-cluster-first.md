# 0001: Local cluster first

## Status

Accepted

## Context

The platform needs a cluster for every stage. A cloud cluster costs money each session and needs a teardown each time.

## Decision

Build and check stages 3 to 10 on a local kind cluster. Add a cloud cluster with Terraform in stage 11.

## Consequences

- Anyone can run the repo without a cloud account.
- No cloud-only features until stage 11.
- Local resources, mainly memory, limit how many components run at once.
