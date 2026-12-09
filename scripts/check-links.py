"""Check that every relative link in the repo's Markdown files points to an existing path."""

import os
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
SKIP_DIRS = {".git", ".venv-docs", "node_modules", "site"}
LINK = re.compile(r"\]\((?:<([^>]+)>|([^)\s]+))[^)]*\)")
SCHEME = re.compile(r"[a-z][a-z0-9+.-]*:", re.IGNORECASE)


def markdown_files():
    for folder, subfolders, names in os.walk(ROOT):
        subfolders[:] = sorted(d for d in subfolders if d not in SKIP_DIRS)
        for name in sorted(names):
            if name.endswith(".md"):
                yield Path(folder, name)


def main():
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


if __name__ == "__main__":
    sys.exit(main())
