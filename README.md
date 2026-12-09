# platform-engineering

A platform that gives teams service templates, self-service infrastructure, GitOps deployment, cluster policies, signed images, observability and a developer portal. It runs on a local kind cluster, with a GKE cluster for the full observability profile. The stages below show what exists today and what is still planned.

The project has a landing page at <https://franklindot04.github.io/platform-engineering/>. The guides and decision records are published under it at <https://franklindot04.github.io/platform-engineering/docs/>. The landing page source is in [landing](landing), and [scripts/build-site.sh](scripts/build-site.sh) builds the two into one site.

## Stages

| Stage | Issue | Status |
| --- | --- | --- |
| 1 | Set up repo layout and README (#1) | Done |
| 2 | Add pull request checks (#2) | Done |
| 3 | Create a local cluster with kind (#3) | Done |
| 4 | Bootstrap Argo CD (#4) | Done |
| 5 | Add platform add-ons through GitOps (#5) | Done |
| 6 | Add the first service template (#6) | Done |
| 7 | Build, scan and sign images (#7) | Done |
| 8 | Enforce cluster policies (#8) | Done |
| 9 | Add metrics, logs and traces (#9) | Done. Runs in the full profile only, checked on the cloud cluster |
| 10 | Add a developer portal (#10) | Done |
| 11 | Add a cloud environment with Terraform (#11) | Done |
| 12 | Publish the docs site (#19) | Done |
| 13 | Write the walkthrough and prepare v1.0.0 (#12) | Done |
| 14 | Add a landing page and move the docs to /docs/ (#36) | Done |

## Checks

The same checks run on every pull request and locally, through pre-commit. To run them locally:

1. Install [pre-commit](https://pre-commit.com).
2. Run `pre-commit install` once. The checks then run on each commit.
3. Run `pre-commit run --all-files` to check the whole repo.

The checks are:

- `trailing-whitespace`: no trailing whitespace, except Markdown line breaks
- `end-of-file-fixer`: files end with one newline
- `check-yaml`: YAML files parse
- `check-merge-conflict`: no merge conflict markers
- `mixed-line-ending`: LF line endings
- `yamllint`: YAML style, using [.yamllint.yml](.yamllint.yml)
- `actionlint`: GitHub Actions workflows
- `shellcheck`: shell scripts
- `check-links`: relative links in Markdown files point to existing paths

## Local setup

To create the local cluster, see [docs/local-setup.md](docs/local-setup.md). To install Argo CD on it, see [docs/argocd.md](docs/argocd.md). For the add-ons it installs, see [docs/addons.md](docs/addons.md). To create, build and deploy a service, see [docs/templates.md](docs/templates.md). For how CI builds, scans, signs and publishes images, see [docs/supply-chain.md](docs/supply-chain.md). For the admission rules, see [docs/policies.md](docs/policies.md). For metrics, logs, traces, dashboards and alerts, see [docs/observability.md](docs/observability.md). For the cloud environment on Google Cloud, see [docs/cloud.md](docs/cloud.md). For the developer portal, its catalog and the service template, see [docs/portal.md](docs/portal.md). For how the docs site is built and published, see [docs/docs-site.md](docs/docs-site.md). To go from an empty laptop to a running service in stage order, follow [docs/walkthrough.md](docs/walkthrough.md). For how the parts fit together, see [docs/architecture.md](docs/architecture.md). For known problems and their fixes, see the [runbooks](docs/runbooks/README.md). For what each release added, see [CHANGELOG.md](CHANGELOG.md). The local cluster runs the core profile, without the observability stack. See [docs/argocd.md](docs/argocd.md#profiles).

## Repo layout

Except for `catalog`, `docs`, `docs/adr`, `gitops`, `infrastructure`, `observability`, `platform`, `policies`, `portal`, `scripts`, `services` and `templates`, each folder holds only a README for now.

- [docs/adr](docs/adr): decision records (#1)
- [docs/runbooks](docs/runbooks): runbooks for known problems (#12)
- [landing](landing): the landing page at the root of the Pages site, with its styles, script, images and fonts (#36)
- [platform](platform): kind config (#3), Argo CD values (#4)
- [gitops](gitops): root application and child applications (#4), add-ons (#5), Kyverno and policies applications (#8), core and full profiles (#9)
- [gitops/apps-full](gitops/apps-full): observability applications for the full profile, applied with `root-full` (#9)
- [gitops/apps-kind](gitops/apps-kind): applications for kind clusters only, applied with `root-kind`: metrics-server (#11)
- [templates](templates): service templates, starting with a Go service (#6), and its portal template `templates/portal-template.yaml` (#10)
- [services](services): services created from the templates, starting with `hello` (#6)
- [policies](policies): Kyverno policies and their CLI tests (#8)
- [observability](observability): Grafana dashboards and alert rule tests (#9)
- [portal](portal): developer portal, a Backstage app that runs locally (#10)
- [catalog](catalog): the portal catalog: group, system, clusters and platform components (#10)
- [infrastructure](infrastructure): Terraform for the cloud environment on Google Cloud: the foundation and the session cluster (#11)
- [scripts](scripts): link check (#2), cluster scripts (#3), Argo CD bootstrap script (#4), new service and image load scripts (#6), cloud session scripts (#11), portal scripts (#10), site build script (#36)

## Decisions

Decision records are in [docs/adr](docs/adr).

## License

MIT. See [LICENSE](LICENSE).
