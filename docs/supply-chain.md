# Image supply chain

The [images workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/images.yml) builds, scans, signs and publishes the image for every service that has a Dockerfile under `services`. The reasons for the scanner choice are in [decision record 0004](adr/0004-grype-on-syft-sbom.md).

## What runs

The workflow runs on pull requests and pushes to `main` that change `services/**` or the workflow file. It can also be started by hand with `workflow_dispatch`.

| Job | When | Permissions | What it does |
| --- | --- | --- | --- |
| `discover` | every run | `contents: read` | Lists `services/*/Dockerfile` and outputs the service names as a JSON matrix |
| `scan` | pull requests | `contents: read` | Builds `<name>:pr`, generates an SPDX JSON SBOM with Syft and scans the SBOM with Grype. Fails on critical findings. Nothing is pushed |
| `publish` | push to `main`, or a manual run on `main` | `contents: read`, `packages: write`, `id-token: write` | Builds the image, generates and scans the SBOM as in `scan`, then pushes, signs and attests the image |

The workflow default is `contents: read`. Only `publish` gets `packages: write`, to push to GitHub Container Registry, and `id-token: write`, to get the OIDC token for keyless signing.

The `publish` steps, in order:

1. Log in to `ghcr.io` with `GITHUB_TOKEN`, through `docker login --password-stdin`.
2. Build the image once.
3. Generate the SBOM and scan it. A critical finding fails the job before anything is pushed.
4. Push the image.
5. Read the digest of the pushed image.
6. Sign the image by digest with `cosign sign`.
7. Attach the SBOM to the image by digest with `cosign attest --type spdxjson`.
8. Write the image reference with its digest to the job summary.

Signing is keyless. Cosign gets a short-lived certificate for the workflow identity and records the signature in the public transparency log.

Every action is pinned to a commit SHA, with the tag in a comment.

## Image names and tags

```text
ghcr.io/<owner in lower case>/platform-engineering/<name>:<full commit SHA>
```

For the `hello` service on this repo that is `ghcr.io/franklindot04/platform-engineering/hello:<sha>`. Tags can move. Signatures and attestations are attached to the digest, so verify and deploy by digest.

## Verify an image

Install cosign:

```bash
brew install cosign
```

Read the digest for a tag. The `Digest` line has the value.

```bash
docker buildx imagetools inspect ghcr.io/franklindot04/platform-engineering/hello:<sha>
```

Verify the signature:

```bash
cosign verify ghcr.io/franklindot04/platform-engineering/hello@<digest> \
  --certificate-identity https://github.com/Franklindot04/platform-engineering/.github/workflows/images.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

Verify the SBOM attestation:

```bash
cosign verify-attestation ghcr.io/franklindot04/platform-engineering/hello@<digest> \
  --type spdxjson \
  --certificate-identity https://github.com/Franklindot04/platform-engineering/.github/workflows/images.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

Both commands fail if the image was not signed by the images workflow on `main` of this repo.

## Package visibility

A new GHCR package under a personal account starts private. After the first push of a service, open the package settings on GitHub and set the visibility to public. The local cluster can then pull the image without credentials.

## Admission

The `verify-image-signatures` policy checks the same identity and issuer when a pod is created in a namespace with the platform label. See [cluster policies](policies.md).

The `hello` application runs the signed image by digest. See [gitops/apps/hello.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/gitops/apps/hello.yaml).
