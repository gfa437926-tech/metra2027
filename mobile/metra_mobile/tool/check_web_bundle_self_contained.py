#!/usr/bin/env python3
"""Check that the generated Flutter Web entry point references local assets."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse
import re
import sys

web_root = Path("build/web")
index = web_root / "index.html"
if not index.is_file():
    print("build/web/index.html is missing; build Web before auditing it.", file=sys.stderr)
    raise SystemExit(2)

class AssetParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.assets = []
    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "script" and attrs.get("src"):
            self.assets.append(attrs["src"])
        if tag == "link" and attrs.get("href"):
            rel = attrs.get("rel", "").lower().split()
            if any(x in rel for x in ("modulepreload", "preload", "stylesheet")):
                self.assets.append(attrs["href"])

parser = AssetParser()
parser.feed(index.read_text(encoding="utf-8"))
errors = []
for value in parser.assets:
    parsed = urlparse(value)
    if parsed.scheme or parsed.netloc or value.startswith("//"):
        errors.append(f"remote HTML asset reference: {value}")
        continue
    target = (web_root / parsed.path.lstrip("/")).resolve()
    if not target.is_relative_to(web_root.resolve()):
        errors.append(f"asset escapes build directory: {value}")
    elif not target.is_file():
        errors.append(f"referenced local asset is missing: {value}")

# Also catch remote executable URLs embedded in generated JS/HTML.
remote_exec = re.compile(
    r"""https?://[^\s'"><)]+\.(?:js|mjs|wasm|dart|so|dll|dylib|dex|jar|apk)(?:[?#][^\s'"><)]*)?""",
    re.IGNORECASE,
)
for file in web_root.rglob("*"):
    if file.is_file() and file.suffix.lower() in {".html", ".js", ".mjs"}:
        try:
            content = file.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        for match in remote_exec.finditer(content):
            errors.append(f"remote executable URL in {file}: {match.group(0)}")

if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)

print(f"Web bundle audit passed: {len(parser.assets)} local entry-point assets checked.")
