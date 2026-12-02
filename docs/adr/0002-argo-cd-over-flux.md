# 0002: Argo CD over Flux

## Status

Accepted

## Context

The platform needs a GitOps controller.

## Decision

Use Argo CD. The reasons are:

- It has a UI that shows sync and health.
- It supports the app-of-apps pattern.
- It is widely used.

## Consequences

- Argo CD uses more memory than Flux.
- Dex and notifications are turned off locally.
- The UI is reached with port-forward.
