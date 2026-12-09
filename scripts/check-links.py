"""Check links.

With no arguments, check that every relative link in the repo's Markdown files points
to an existing path.

With --site DIR, check the assembled Pages site that scripts/build-site.sh writes: every
local href, src, meta refresh target and CSS url() in DIR must point to a file in DIR.
"""

import argparse
import os
import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
SKIP_DIRS = {".git", ".venv-docs", "node_modules", "site", "_site"}
# Root-relative links in the built site start with the Pages project path.
SITE_PREFIX = "/platform-engineering/"
CSS_URL = re.compile(r"url\(\s*['\"]?([^'\")]+)['\"]?\s*\)")
REFRESH_URL = re.compile(r"url=(.+)$", re.IGNORECASE)
LINK = re.compile(r"\]\((?:<([^>]+)>|([^)\s]+))[^)]*\)")
SCHEME = re.compile(r"[a-z][a-z0-9+.-]*:", re.IGNORECASE)


def markdown_files():
    for folder, subfolders, names in os.walk(ROOT):
        subfolders[:] = sorted(d for d in subfolders if d not in SKIP_DIRS)
        for name in sorted(names):
            if name.endswith(".md"):
                yield Path(folder, name)


def check_markdown():
    checked = 0
    missing = 0
    for path in markdown_files():
        for match in LINK.finditer(path.read_text(encoding="utf-8")):
            target = match[1] or match[2]
            if target.startswith("#") or SCHEME.match(target):
                continue
            checked += 1
            relative = unquote(re.split(r"[#?]", target, maxsplit=1)[0])
            if not (path.parent / relative).exists():
                missing += 1
                print(f"missing: {path.relative_to(ROOT)} -> {target}")
    print(f"checked {checked} links, {missing} missing")
    return 1 if missing else 0


class LinkCollector(HTMLParser):
    """Collect the URLs an HTML page links to or loads."""

    ATTRS = {"href", "src"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.urls = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        for name in self.ATTRS:
            if attrs.get(name):
                self.urls.append(attrs[name])
        if tag == "meta" and (attrs.get("http-equiv") or "").lower() == "refresh":
            match = REFRESH_URL.search(attrs.get("content") or "")
            if match:
                self.urls.append(match[1].strip())


def resolve(site, base_dir, url):
    """Return the file a local URL points to, or None for a URL to skip."""
    if not url or url.startswith(("#", "data:", "mailto:", "javascript:")):
        return None
    if SCHEME.match(url) or url.startswith("//"):
        return None
    path = unquote(urlsplit(url).path)
    if not path:
        return None
    if path.startswith(SITE_PREFIX):
        target = site / path[len(SITE_PREFIX):]
    elif path.startswith("/"):
        target = site / path.lstrip("/")
    else:
        target = base_dir / path
    if path.endswith("/") or target.is_dir():
        target = target / "index.html"
    return target


def check_site(site):
    site = site.resolve()
    if not (site / "index.html").is_file():
        print(f"missing: {site}/index.html. Run scripts/build-site.sh first.")
        return 1
    checked = 0
    missing = 0
    files = sorted(p for p in site.rglob("*") if p.suffix in {".html", ".css"})
    for path in files:
        text = path.read_text(encoding="utf-8", errors="replace")
        if path.suffix == ".html":
            collector = LinkCollector()
            collector.feed(text)
            urls = collector.urls
            # The landing 404 page sets its base to the site root.
            base_dir = site if path == site / "404.html" else path.parent
        else:
            urls = CSS_URL.findall(text)
            base_dir = path.parent
        for url in urls:
            target = resolve(site, base_dir, url)
            if target is None:
                continue
            checked += 1
            if not target.exists():
                missing += 1
                print(f"missing: {path.relative_to(site)} -> {url}")
    print(f"checked {checked} links in {len(files)} files under {site.name}/, {missing} missing")
    return 1 if missing else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--site", type=Path, help="check the assembled site in this folder")
    args = parser.parse_args()
    if args.site:
        return check_site(args.site)
    return check_markdown()


if __name__ == "__main__":
    sys.exit(main())
