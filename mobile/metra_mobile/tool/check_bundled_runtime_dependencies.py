#!/usr/bin/env python3
"""Fail CI when Dart/Flutter packages use non-bundled source types.

Hosted pub.dev packages are resolved at build time and compiled into the app.
Git and path dependencies are intentionally rejected for reproducible builds.
"""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
pubspec = root / "pubspec.yaml"
lockfile = root / "pubspec.lock"

if not pubspec.is_file() or not lockfile.is_file():
    print("pubspec.yaml and pubspec.lock are required.", file=sys.stderr)
    raise SystemExit(2)

manifest = pubspec.read_text(encoding="utf-8")
lock = lockfile.read_text(encoding="utf-8")

# Local and Git dependencies can bypass the pinned hosted package resolution.
for pattern, label in ((r"(?m)^\s+(?:git|path):", "git/path dependency"),
                       (r"(?m)^\s+sdk:\s*(?!flutter\s*$)[^#]+", "non-Flutter SDK dependency")):
    if re.search(pattern, manifest):
        print(f"Forbidden {label} declaration in pubspec.yaml.", file=sys.stderr)
        raise SystemExit(1)

sources = re.findall(r"(?m)^  source:\s*([^\s#]+)", lock)
if not sources:
    print("No package sources found in pubspec.lock.", file=sys.stderr)
    raise SystemExit(2)

unsupported = sorted(set(sources) - {"hosted", "sdk"})
if unsupported:
    print("Non-bundled dependency source(s) found: " + ", ".join(unsupported),
          file=sys.stderr)
    raise SystemExit(1)

print(f"Dependency source policy passed: {len(sources)} locked packages use hosted or SDK sources.")
