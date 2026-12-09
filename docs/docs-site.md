# Docs site

The pages in `docs` are published at <https://franklindot04.github.io/platform-engineering/docs/>. The root of the same Pages site, <https://franklindot04.github.io/platform-engineering/>, is the project's landing page. The docs are built with Zensical. The reasons are in [ADR 0010](adr/0010-zensical-for-the-docs-site.md).

## How the site is laid out

The Pages site has three parts:

- The landing page at the root. Its source is the [landing](https://github.com/Franklindot04/platform-engineering/tree/main/landing) folder: plain HTML, CSS and JavaScript, with its images and fonts, the tab icons (`favicon.ico` at the root and the SVG, PNG and Apple touch icons in `assets/img`) and `site.webmanifest`.
- The docs under `docs/`, built from the Markdown in `docs`.
- A redirect page at each path the docs had before they moved under `docs/`, such as `/walkthrough/`. It sends the reader to the same page under `docs/` and keeps any `#heading` in the link.

The docs look like the landing page. [docs/stylesheets/theme.css](https://github.com/Franklindot04/platform-engineering/blob/main/docs/stylesheets/theme.css) sets the colours, the dark sidebar and the fonts. Inter and JetBrains Mono are served from `docs/stylesheets/fonts`, so `font = false` in `zensical.toml` stops the theme from loading fonts from Google. The logo in the header and the "Project home" entry at the top of the menu link back to the landing page.

Each diagram on a docs page has an Expand control that opens it on its own, fitted to the window, or at full size with scrolling on a narrow screen. In the overlay, the toolbar buttons, the + and − keys, or Ctrl or Cmd with the mouse wheel zoom from 25% to 400%, 0 or Fit returns to the opening size, and a mouse drag pans a diagram larger than the window. [docs/javascripts/diagram-zoom.js](https://github.com/Franklindot04/platform-engineering/blob/main/docs/javascripts/diagram-zoom.js) adds it, loaded through `extra_javascript` in `zensical.toml`.

## How it is built and deployed

The docs are configured in [zensical.toml](https://github.com/Franklindot04/platform-engineering/blob/main/zensical.toml) at the repo root. `site_url` ends in `/docs/`, so the docs are built for that path. Zensical reads the Markdown in `docs` and writes HTML to `site`.

[scripts/build-site.sh](https://github.com/Franklindot04/platform-engineering/blob/main/scripts/build-site.sh) builds the whole Pages site in `_site`:

1. It runs `zensical build --clean --strict`.
2. It copies `landing` to the root of `_site` and `site` to `_site/docs`.
3. It writes the redirect pages. It never overwrites a file the landing page provides.
4. It prints how many pages and redirects it wrote, and exits non-zero on any failure.

git ignores both `site` and `_site`.

The [docs workflow](https://github.com/Franklindot04/platform-engineering/blob/main/.github/workflows/docs.yml) runs on pull requests and on pushes to `main` that change `docs`, `landing`, `zensical.toml`, `docs/requirements.txt`, `scripts/build-site.sh`, `scripts/check-links.py` or the workflow, and can be started by hand:

1. The `build` job installs the packages in `docs/requirements.txt`, runs `scripts/build-site.sh` and then `python scripts/check-links.py --site _site`. On a pull request it stops there.
2. On a push to `main`, or a manual run on `main`, `build` also uploads `_site` as the Pages artifact.
3. The `deploy` job publishes that artifact to GitHub Pages.

Pages must be set to deploy from GitHub Actions in the repository settings.

## Build it locally

From the repo root:

```sh
python3 -m venv .venv-docs
.venv-docs/bin/pip install -r docs/requirements.txt
scripts/build-site.sh
python3 scripts/check-links.py --site _site
```

The script uses zensical from `.venv-docs` if it is there, otherwise zensical on PATH. To look at the whole site, landing page, docs and redirects, serve `_site` and open <http://127.0.0.1:8000/>:

```sh
python3 -m http.server 8000 --bind 127.0.0.1 --directory _site
```

After a rebuild, reload the page with the cache bypassed (Shift with the reload button), so the browser does not keep using old copies of the scripts and styles.

To preview only the docs while you edit, with a reload on each change:

```sh
.venv-docs/bin/zensical serve
```

The link to the landing page does not work in this preview, because it serves only the docs.

`.venv-docs` is ignored by git and by the link check.

The strict build fails on any warning, including a relative link to a page or file that does not exist in `docs`, and a link to a heading that does not exist.

## Links

- A link from one page in `docs` to another stays relative, such as `[Argo CD](argocd.md#profiles)` or `[ADR 0007](adr/0007-cluster-profiles.md)`. The strict build checks these links.
- A link to a file outside `docs` is an absolute link to that file on `main` on GitHub: `https://github.com/Franklindot04/platform-engineering/blob/main/<path>` for a file, `.../tree/main/<path>` for a folder. A relative link such as `../gitops/apps` works on GitHub but not on the site, because the site holds only `docs`.

`scripts/check-links.py` checks relative links in every Markdown file in the repo and skips absolute links. With `--site _site` it checks the built site instead: every local link, image, script, stylesheet, font and redirect target in the landing page, the docs and the redirect pages must point to a file in `_site`.

## Add a page

1. Add the Markdown file to `docs`, or a decision record to `docs/adr`.
2. Add it to `nav` in `zensical.toml`, in the place it should be read. A page left out of `nav` is still built, but has no menu entry.
3. For a decision record, also add it to the table in [docs/adr/README.md](adr/README.md).
4. Run `scripts/build-site.sh` and `python3 scripts/check-links.py --site _site`.

## Update the pinned packages

`docs/requirements.txt` pins Zensical and every package it installs. To update them:

1. Create a new virtual environment and install the new Zensical version, for example `pip install zensical==<version>`.
2. Replace the package lines in `docs/requirements.txt` with the output of `pip freeze --exclude pip`. Keep the comment line at the top.
3. Run `scripts/build-site.sh` and fix what the strict build reports.
4. Read the Zensical release notes for config changes, and open a pull request with the new file.
