# Developer portal

The portal is a Backstage app in [portal](https://github.com/Franklindot04/platform-engineering/tree/main/portal). It runs on your machine, next to the code, not in the cluster. The decision is in [ADR 0009](adr/0009-portal-outside-the-cluster.md).

## What it shows

- **Catalog**: the group `platform`, the system `platform-engineering`, the two clusters as Resources (`kind-platform` and `gke-platform`), one Component per platform part (Argo CD, the add-ons, Kyverno and the policies, the observability stack), the portal itself and every service under `services`. Each entry links to its source folder or file on GitHub and to its doc.
- **Dependencies**: each Component lists what it depends on. Core parts depend on both clusters, the observability stack on the GKE cluster only and metrics-server on the kind cluster only. Services depend on the clusters, `namespaces` and `platform-config`, which creates the Gateway.
- **Create**: the template `Go service`, which creates a new service as a pull request.

The catalog files are in [catalog](https://github.com/Franklindot04/platform-engineering/tree/main/catalog):

| File | What it holds |
| --- | --- |
| [all.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/all.yaml) | The Location that lists every other catalog file. The portal reads only this file |
| [org.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/org.yaml) | The group `platform` and the user `guest` that local sign-in uses |
| [system.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/system.yaml) | The system `platform-engineering` |
| [clusters.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/clusters.yaml) | The kind and GKE clusters |
| [components.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/components.yaml) | The platform parts |

`all.yaml` also lists [portal/catalog-info.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/portal/catalog-info.yaml), `services/*/catalog-info.yaml` and the template [templates/portal-template.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/templates/portal-template.yaml). File locations accept a glob, so a new service is picked up without changing `all.yaml`.

## Create a GitHub token

The portal reads the repository and opens pull requests with a fine-grained personal access token:

1. On GitHub, open Settings, Developer settings, Personal access tokens, Fine-grained tokens, and choose Generate new token.
2. Under Repository access, choose Only select repositories and pick `Franklindot04/platform-engineering`.
3. Under Repository permissions, set Contents to Read and write and Pull requests to Read and write. Metadata becomes Read-only by itself. Leave everything else at No access.
4. Generate the token and copy it.

Save it for the portal:

```bash
scripts/portal-token.sh
```

The script asks for the token without showing it, refuses an empty value and writes `GITHUB_TOKEN=<token>` to `portal/.env` with mode 600. It prints only a confirmation. `portal/.env` is ignored by git. The portal config reads the token from `GITHUB_TOKEN` in [portal/app-config.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/portal/app-config.yaml) and holds no value.

## Start the portal

You need Node 24. Run `corepack enable` once, so `yarn` uses the version pinned in `portal/package.json`. Then install the packages:

```bash
cd portal && yarn install
```

Start it from the repo root:

```bash
scripts/portal-start.sh
```

The script:

1. Loads `portal/.env` if it exists, without printing it. Without the file the portal still starts, but the template cannot open a pull request.
2. Starts the backend with `yarn workspace backend start` in the background.
3. Waits up to 120 seconds until the backend answers on http://127.0.0.1:7007/.backstage/health/v1/readiness. If it never answers, the script stops the backend and exits with an error.
4. Starts the app with `yarn workspace app start` in the foreground.

The backend starts first and the app only once the backend answers, because starting both at once can make the backend's dev startup time out: every backend plugin fails with `IPC request 'DevDataStore.load' timed out` while the first build of the app keeps the parent process busy.

Stop the portal with Ctrl+C. On Ctrl+C, an error or a normal exit, the script stops the backend and its child processes, so nothing keeps listening on port 7007. The script refuses to start when a backend already answers on port 7007.

| Port | What runs there |
| --- | --- |
| 3000 | The app, open http://localhost:3000. The Grafana port-forward in [observability](observability.md#open-the-uis) uses the same port, so stop one before starting the other |
| 7007 | The backend: catalog, scaffolder and auth |

Sign in as guest. The guest is the user `guest` from `catalog/org.yaml`, a member of `platform`. The catalog lives in memory and is read again from the files when the backend starts.

## Create a service from the portal

Choose Create, then Go service, and enter a name and a short description. The name follows the rule of `scripts/new-service.sh`: a lowercase DNS label, a-z, 0-9 and -, at most 63 characters.

The template in [templates/portal-template.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/templates/portal-template.yaml) runs three steps:

1. `fetch:plain` copies `./go-service`, which is [templates/go-service](https://github.com/Franklindot04/platform-engineering/tree/main/templates/go-service), into `services/<name>` in a temporary workspace.
2. `platform:service:rename` sets the service name in the copy.
3. `publish:github:pull-request` opens a pull request on the branch `feat/new-service-<name>`, titled `Add the <name> service`, with a commit of the same message. The description is Markdown with two headings: What changed, with the new folder and the description you entered, and Next steps, with the steps that are still done by hand: test the service, load the image, add the Application, and add the service to the matrix in `.github/workflows/services.yml`. The next steps use the same wording as the end of `scripts/new-service.sh`. When one changes, change the other.

The result page links to the pull request and to the component `<name>` in the catalog. The component shows up after the pull request is merged and the portal reads the catalog again, for example after a restart.

The template file sits in `templates`, next to `templates/go-service` and not inside it, so new services do not get a copy of it. It cannot move to another folder: for a template read from a file location, `fetch:plain` resolves a relative url from the template file's folder and refuses a path outside it, such as `../go-service`.

### The action platform:service:rename

The template copy is a buildable service with the literal name `go-service`, because CI builds it as it is. A new service needs that name replaced, the same way `scripts/new-service.sh` does it. No built-in action does that on an existing folder: `fetch:template` would need Nunjucks placeholders in the template files, and those would break the CI build of `templates/go-service`.

The action is in [portal/packages/backend/src/modules/serviceRename](https://github.com/Franklindot04/platform-engineering/tree/main/portal/packages/backend/src/modules/serviceRename), a backend module registered in `portal/packages/backend/src/index.ts`. It takes `name` and `path`, relative to the workspace. It walks every file under `path`, skips binary files, and applies the same two replacements as `scripts/new-service.sh`, in the same order:

1. `templates/go-service` with `services/<name>`, for the Go module path and the source location in `catalog-info.yaml`
2. `go-service` with `<name>`

It rejects names that `new-service.sh` rejects, and paths outside the workspace. When the template changes, keep the two replacements the same in both places, see [service templates](templates.md#create-a-service).

## Add a component to the catalog

- A new service gets `catalog-info.yaml` from the template, so `services/<name>/catalog-info.yaml` is picked up by the glob in `all.yaml`.
- A new platform part: add a Component to [catalog/components.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/components.yaml) with `spec.type: platform-addon`, `lifecycle: experimental`, `system: platform-engineering`, `owner: group:platform`, the annotation `backstage.io/source-location`, a link to its doc, and `dependsOn` for the cluster and the parts it needs.
- A new catalog file: add it to `spec.targets` in [catalog/all.yaml](https://github.com/Franklindot04/platform-engineering/blob/main/catalog/all.yaml). Targets start with `./` or `../` and resolve from the `catalog` folder.
- A new kind: allow it in `catalog.rules` in `portal/app-config.yaml`.

Check the catalog before you push:

```bash
cd portal && yarn check:catalog
```

## CI

[.github/workflows/portal.yml](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/portal.yml) runs on pull requests and pushes to main that change `portal`, `catalog`, `templates`, a `services/*/catalog-info.yaml` or the workflow itself. In `portal` it runs:

1. `corepack enable` and `yarn install --immutable`
2. `yarn tsc`
3. `yarn test:rename`, the unit test of `platform:service:rename`
4. `yarn build:backend`
5. `yarn check:catalog`: [portal/scripts/check-catalog.js](https://github.com/Franklindot04/platform-engineering/blob/main/portal/scripts/check-catalog.js) reads `catalog/all.yaml` and every file it reaches, validates each entity with `@backstage/catalog-model`, fails when an owner, system, dependency or group relation points to an entity that is not in the catalog, and prints the entity count.
