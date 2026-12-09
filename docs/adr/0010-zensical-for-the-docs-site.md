# 0010: Zensical for the docs site

## Status

Accepted

## Context

The guides in `docs` and the decision records in `docs/adr` are read on GitHub today. A site gives them navigation, search and one place to link to, and GitHub Pages can host it from this repository.

The usual choice for a Markdown site is Material for MkDocs. It is in its final maintenance period: it gets fixes but no new features. Its team now builds Zensical, which reads the same Markdown, the same extensions and a similar configuration.

Zensical is before 1.0. Its configuration and output can change between releases.

## Decision

Build the site with Zensical, configured in `zensical.toml`, and publish it to GitHub Pages from the docs workflow.

- Zensical is pinned to one version, and every Python package it installs is pinned in `docs/requirements.txt`.
- An upgrade is a pull request that changes `docs/requirements.txt` and passes the strict build.
- The pages stay plain Markdown. Links between pages are relative. Links to files outside `docs` point to the file on GitHub.

Options compared:

- Material for MkDocs: stable and well known, but no new features, and a move away from it later.
- Zensical: same team and same Markdown, still changing before 1.0.
- No site: the files stay readable on GitHub, without search or navigation across pages.

## Consequences

- Pages render the same on GitHub and on the site, because they use only plain Markdown.
- A Zensical upgrade can change the config or fail the strict build. It is done on purpose, not by a floating version.
- If Zensical changes direction, stops, or drops something the site needs, the plan is:
  1. Keep building with the pinned version while it still works.
  2. Move to another generator that reads Markdown, such as MkDocs with its built-in theme. Only `zensical.toml`, `docs/requirements.txt` and the workflow change, not the pages.
