# Changelog

The release tags on GitHub carry the details of each release.

## v1.0.0

### Added

- Docs site built with Zensical and published to GitHub Pages (#34)
- Walkthrough from an empty laptop to a running, signed and monitored service
- Runbooks for a cluster that does not start, Argo CD sync failures, policy denials and finding a trace
- Architecture page with diagrams of the local cluster, the cloud additions and the path of a change
- This changelog
- Landing page at the root of the Pages site, with light and dark themes and self-hosted fonts (#36)
- Redirects from the old docs paths to their new place under `/docs/` (#36)
- An Expand control on each docs diagram that opens it on its own, fitted to the window, with zoom from 25% to 400% and drag to pan (#36)
- A tab icon on the landing page and the docs, with an Apple touch icon and a web app manifest for the landing page (#38)

### Changed

- The docs moved to `/docs/` and have a look that matches the landing page (#36)
- The landing page content is up to 1320px wide, with a larger hub diagram and paragraphs kept at their old width (#36)
- On wide screens the docs sidebar sits against the left edge and runs the full height of the window (#36)
- The docs workflow builds the landing page and the docs into one site with `scripts/build-site.sh`, and checks its links (#36)
- On tablets and phones the landing page header stays on one row with Docs and GitHub in the menu, the footer links sit in an even grid, and terminal lines no longer wrap (#40)
- The wordmark shows the site icon beside the name, in the landing page, the 404 page and the docs header (#40)

## v0.5.0

### Added

- Developer portal: Backstage with the platform catalog and a Go service template that opens a pull request (#31)

### Changed

- Plain HTTP on `*.platform.test` gets a 301 to HTTPS at the gateway (#30)

## v0.4.0

### Added

- Metrics, trace export and JSON request logs with trace IDs in the service template (#24)
- Observability stack in the full profile: Prometheus, Alertmanager, Loki, Tempo, the OpenTelemetry Collector and Grafana (#25)
- Cloud foundation on Google Cloud: budget alert, state bucket and Workload Identity Federation for CI (#27)
- GKE session cluster, the session scripts and a read-only Terraform plan on pull requests (#28)

### Changed

- Argo CD application controller settings (#26)

## v0.3.0

### Added

- Image build, SBOM, scan, keyless signing and SBOM attestation in CI (#21)
- Kyverno admission policies for labels, resources, image tags, the registry and signatures (#23)

## v0.2.0

### Added

- Platform add-ons through GitOps: Gateway API, cert-manager, Traefik and the platform Gateway (#18)
- First service template, a Go HTTP service with a Helm chart, and the `hello` service (#20)

## v0.1.0

### Added

- Repo layout and README (#13)
- Pull request checks through pre-commit (#14)
- Local kind cluster with scripts to create and delete it (#16)
- Argo CD bootstrap with the app-of-apps root application (#17)
