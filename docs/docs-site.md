# Docs site

The pages in `docs` are published as a site at <https://franklindot04.github.io/platform-engineering/>. The site is built with Zensical. The reasons are in [ADR 0010](adr/0010-zensical-for-the-docs-site.md).

## How it is built and deployed

The site is configured in [zensical.toml](https://github.com/Franklindot04/platform-engineering/blob/main/zensical.toml) at the repo root. It reads the Markdown in `docs` and writes HTML to `site`, which git ignores.

The [docs workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/docs.yml) runs on pull requests and on pushes to `main` that change `docs`, `zensical.toml`, `docs/requirements.txt` or the workflow, and can be started by hand:

1. The `build` job installs the packages in `docs/requirements.txt` and runs `zensical build --clean --strict`. On a pull request it stops there.
2. On a push to `main`, or a manual run on `main`, `build` also uploads `site` as the Pages artifact.
3. The `deploy` job publishes that artifact to GitHub Pages.

Pages must be set to deploy from GitHub Actions in the repository settings.

## Build it locally

From the repo root:

```sh
python3 -m venv .venv-docs
.venv-docs/bin/pip install -r docs/requirements.txt
.venv-docs/bin/zensical build --clean --strict
```

The site is in `site`. To preview it in a browser while you edit:

```sh
.venv-docs/bin/zensical serve
```

`.venv-docs` is ignored by git and by the link check.

The strict build fails on any warning, including a relative link to a page or file that does not exist in `docs`, and a link to a heading that does not exist.

## Links

- A link from one page in `docs` to another stays relative, such as `[Argo CD](argocd.md#profiles)` or `[ADR 0007](adr/0007-cluster-profiles.md)`. The strict build checks these links.
- A link to a file outside `docs` is an absolute link to that file on `main` on GitHub: `https://github.com/Franklindot04/platform-engineering/blob/main/<path>` for a file, `.../tree/main/<path>` for a folder. A relative link such as `../gitops/apps` works on GitHub but not on the site, because the site holds only `docs`.

`scripts/check-links.py` checks relative links in every Markdown file in the repo and skips absolute links.

## Add a page

1. Add the Markdown file to `docs`, or a decision record to `docs/adr`.
2. Add it to `nav` in `zensical.toml`, in the place it should be read. A page left out of `nav` is still built, but has no menu entry.
3. For a decision record, also add it to the table in [docs/adr/README.md](adr/README.md).
4. Run `zensical build --clean --strict`.

## Update the pinned packages

`docs/requirements.txt` pins Zensical and every package it installs. To update them:

1. Create a new virtual environment and install the new Zensical version, for example `pip install zensical==<version>`.
2. Replace the package lines in `docs/requirements.txt` with the output of `pip freeze --exclude pip`. Keep the comment line at the top.
3. Run `zensical build --clean --strict` and fix what it reports.
4. Read the Zensical release notes for config changes, and open a pull request with the new file.
