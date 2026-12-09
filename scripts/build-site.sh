#!/usr/bin/env bash
# Build the Pages site in _site/: the landing page at the root, the docs under docs/,
# and a redirect page at every old docs path that now lives under docs/.
#
# Usage: scripts/build-site.sh
# Uses zensical from .venv-docs if it exists, otherwise zensical on PATH.
set -euo pipefail

cd "$(dirname "$0")/.."

SITE_URL="https://franklindot04.github.io/platform-engineering"
OUT="_site"
DOCS_BUILD="site"

if [[ -x .venv-docs/bin/zensical ]]; then
  zensical=.venv-docs/bin/zensical
elif command -v zensical >/dev/null 2>&1; then
  zensical=zensical
else
  echo "error: zensical not found. See docs/docs-site.md to install it." >&2
  exit 1
fi

for required in landing/index.html landing/404.html zensical.toml; do
  if [[ ! -f "$required" ]]; then
    echo "error: $required is missing" >&2
    exit 1
  fi
done

# 1. Build the docs. The strict build fails on any warning.
echo "Building the docs"
"$zensical" build --clean --strict

if [[ ! -f "$DOCS_BUILD/index.html" ]]; then
  echo "error: the docs build did not write $DOCS_BUILD/index.html" >&2
  exit 1
fi

# 2. Assemble the site: landing page at the root, docs under docs/.
rm -rf "$OUT"
mkdir -p "$OUT/docs"
cp -R landing/. "$OUT/"
cp -R "$DOCS_BUILD/." "$OUT/docs/"

landing_pages=$(find landing -name '*.html' -type f | wc -l | tr -d ' ')
docs_pages=$(find "$DOCS_BUILD" -name 'index.html' -type f | wc -l | tr -d ' ')

# 3. Write a redirect page at every old docs path. The old docs home is the new
#    landing page, so it gets none, and a file the landing page provides is never
#    overwritten.
redirects=0
skipped=0
while IFS= read -r page; do
  rel="${page#"$DOCS_BUILD"/}"   # for example walkthrough/index.html
  dir="${rel%index.html}"        # for example walkthrough/
  [[ -z "$dir" ]] && continue

  target="$OUT/$rel"
  if [[ -e "$target" ]]; then
    echo "skipped: $rel is provided by the landing page"
    skipped=$((skipped + 1))
    continue
  fi

  # Relative path from the old folder back to the site root, one ../ per level.
  depth=$(awk -F/ '{print NF - 1}' <<<"$dir")
  up=""
  for ((i = 0; i < depth; i++)); do up+="../"; done
  new_rel="${up}docs/${dir}"
  canonical="${SITE_URL}/docs/${dir}"

  mkdir -p "$OUT/$dir"
  cat >"$target" <<EOF
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Moved to docs/${dir}</title>
<meta name="robots" content="noindex">
<link rel="canonical" href="${canonical}">
<meta http-equiv="refresh" content="0; url=${new_rel}">
<script>location.replace("${new_rel}" + location.hash);</script>
</head>
<body>
<p>This page has moved to <a href="${new_rel}">docs/${dir}</a>.</p>
</body>
</html>
EOF
  redirects=$((redirects + 1))
done < <(find "$DOCS_BUILD" -name 'index.html' -type f | sort)

echo "Wrote $OUT/: $landing_pages landing pages, $docs_pages docs pages, $redirects redirects ($skipped skipped)"
echo "To check it locally: python3 -m http.server 8000 --bind 127.0.0.1 --directory $OUT"
echo "Then open http://127.0.0.1:8000/ and, after each rebuild, reload with the cache bypassed."
