#!/usr/bin/env python3
"""Prepare an isolated Android 5/API 21 compatibility build from this app source.

The normal application lockfile and normal Dart sources are intentionally not
modified. The legacy job resolves an API-21-compatible dependency graph and
applies narrow source shims only in its disposable CI checkout.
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

# Flutter 3.32.8 predates DropdownButtonFormField.initialValue (3.35),
# and flutter_secure_storage 9.2.4 predates AndroidOptions.migrateWithBackup
# (10.1). These exact substitutions apply only in the disposable API21 CI
# checkout; the regular app remains on the current APIs and secure migration.
SOURCE_ADAPTATIONS = {
    "lib/core/security/metra_local_secure_store.dart": (
        ("            migrateWithBackup: true,\n", ""),
    ),
    "lib/core/widgets/metra_observation_form.dart": (
        ("        initialValue: _choices[field.id],", "        value: _choices[field.id],"),
    ),
    "lib/features/account/registration_request_screen.dart": (
        ("                      initialValue: _roleCode,", "                      value: _roleCode,"),
    ),
}


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    pubspec = root / "pubspec.yaml"
    if not pubspec.is_file():
        print(f"pubspec.yaml not found: {pubspec}", file=sys.stderr)
        return 2

    pubspec_text = pubspec.read_text(encoding="utf-8")
    for package, (current, compatible) in PINS.items():
        pattern = rf"(?m)^(  {re.escape(package)}:\s*){re.escape(current)}\s*$"
        pubspec_text, count = re.subn(pattern, rf"\g<1>{compatible}", pubspec_text)
        if count != 1:
            print(
                f"Expected exactly one {package}: {current} dependency, found {count}. "
                "Review Android API 21 compatibility pins before building.",
                file=sys.stderr,
            )
            return 1

    # Validate all source adaptation anchors before modifying any file. A
    # future upstream API change must fail closed instead of silently building
    # with a partially adapted legacy source tree.
    adapted_sources: dict[Path, str] = {}
    for relative_path, substitutions in SOURCE_ADAPTATIONS.items():
        source_path = root / relative_path
        if not source_path.is_file():
            print(f"Required Android API 21 source file not found: {relative_path}", file=sys.stderr)
            return 1
        source_text = source_path.read_text(encoding="utf-8")
        for old, new in substitutions:
            count = source_text.count(old)
            if count != 1:
                print(
                    f"Expected exactly one Android API 21 compatibility anchor in "
                    f"{relative_path}, found {count}.",
                    file=sys.stderr,
                )
                return 1
            source_text = source_text.replace(old, new, 1)
        adapted_sources[source_path] = source_text

    # Commit the isolated transformation only after every expected source
    # anchor and dependency pin has passed validation.
    pubspec.write_text(pubspec_text, encoding="utf-8")
    for source_path, source_text in adapted_sources.items():
        source_path.write_text(source_text, encoding="utf-8")

    lockfile = root / "pubspec.lock"
    if lockfile.exists():
        lockfile.unlink()

    print("Prepared isolated Android API 21 dependency pins:")
    for package, (_, compatible) in PINS.items():
        print(f"  {package}: {compatible}")
    print("Applied legacy Flutter/plugin API shims in the isolated CI checkout:")
    for relative_path in SOURCE_ADAPTATIONS:
        print(f"  {relative_path}")
    print("The normal repository pubspec.yaml, pubspec.lock, and Dart sources were not changed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
