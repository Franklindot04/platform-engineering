# 0003: Traefik with Gateway API

## Status

Accepted

## Context

The platform needs a way to route traffic into the cluster. ingress-nginx is retired upstream and gets no further fixes.

## Decision

Use Traefik with Gateway API routes. Plain Ingress is still supported.

## Consequences

- One controller pod handles all incoming traffic.
- Routes use Gateway API resources.
- The Gateway API CRDs are managed separately, at a pinned version.
