#!/usr/bin/env python3
"""Prepare an isolated Android 5/API 21 compatibility build from this app source.

The normal application lockfile is intentionally not modified. The legacy job
resolves a separate, API-21-compatible dependency graph in its CI workspace.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

PINS = {
    "supabase_flutter": ("2.18.2", "2.15.4"),
    "flutter_secure_storage": ("10.3.4", "9.2.4"),
    "shared_preferences": ("^2.5.6", "2.5.3"),
}


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    pubspec = root / "pubspec.yaml"
    if not pubspec.is_file():
        print(f"pubspec.yaml not found: {pubspec}", file=sys.stderr)
        return 2

    text = pubspec.read_text(encoding="utf-8")
    for package, (current, compatible) in PINS.items():
        pattern = rf"(?m)^(  {re.escape(package)}:\s*){re.escape(current)}\s*$"
        text, count = re.subn(pattern, rf"\g<1>{compatible}", text)
        if count != 1:
            print(
                f"Expected exactly one {package}: {current} dependency, found {count}. "
                "Review Android API 21 compatibility pins before building.",
                file=sys.stderr,
            )
            return 1

    pubspec.write_text(text, encoding="utf-8")
    lockfile = root / "pubspec.lock"
    if lockfile.exists():
        lockfile.unlink()

    print("Prepared isolated Android API 21 dependency pins:")
    for package, (_, compatible) in PINS.items():
        print(f"  {package}: {compatible}")
    print("The normal repository pubspec.lock was not changed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
