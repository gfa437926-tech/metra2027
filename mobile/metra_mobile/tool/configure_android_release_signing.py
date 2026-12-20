#!/usr/bin/env python3
"""Require explicit signing material for Android Release variants."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

DEBUG_SIGNING_PATTERN = re.compile(
    r'(?m)^(?P<indent>[ \\t]*)signingConfig\\s*=\\s*signingConfigs\\.getByName\\("debug"\\)\\s*$'
)
BUILD_TYPES_PATTERN = re.compile(r'(?m)^(?P<indent>[ \\t]*)buildTypes\\s*\\{\\s*$')
LEGACY_DEBUG_SIGNING_COMMENTS = re.compile(
    r'(?m)^[ \\t]*// TODO: Add your own signing config for the release build\\.\\n'
    r'[ \\t]*// Signing with the debug keys for now,.*\\n'
)

REQUIRED_MARKERS = (
    'System.getenv("METRA_ANDROID_SIGNING_STORE_FILE")',
    'System.getenv("METRA_ANDROID_SIGNING_STORE_PASSWORD")',
    'System.getenv("METRA_ANDROID_SIGNING_KEY_ALIAS")',
    'System.getenv("METRA_ANDROID_SIGNING_KEY_PASSWORD")',
    'System.getenv("METRA_ANDROID_SIGNING_STORE_TYPE")',
    'signingConfigs.getByName("metraRelease")',
)

SIGNING_BLOCK = '''    signingConfigs {
        create("metraRelease") {
            val metraStoreFile = System.getenv("METRA_ANDROID_SIGNING_STORE_FILE")
            storeFile = metraStoreFile?.takeIf { it.isNotBlank() }?.let { file(it) }
            storePassword = System.getenv("METRA_ANDROID_SIGNING_STORE_PASSWORD")
            keyAlias = System.getenv("METRA_ANDROID_SIGNING_KEY_ALIAS")
            keyPassword = System.getenv("METRA_ANDROID_SIGNING_KEY_PASSWORD")
            storeType = System.getenv("METRA_ANDROID_SIGNING_STORE_TYPE") ?: "JKS"
        }
    }

'''


def configure(path: Path) -> bool:
    if not path.is_file():
        raise SystemExit(f"Android app Gradle file not found: {path}")

    content = path.read_text(encoding="utf-8")
    if 'signingConfigs.getByName("metraRelease")' in content:
        missing = [marker for marker in REQUIRED_MARKERS if marker not in content]
        if missing:
            raise SystemExit(
                "Android Release signing configuration is incomplete: "
                + ", ".join(missing)
            )
        if DEBUG_SIGNING_PATTERN.search(content):
            raise SystemExit("Android Release still contains a debug signing fallback")
        return False

    debug_matches = list(DEBUG_SIGNING_PATTERN.finditer(content))
    build_types_matches = list(BUILD_TYPES_PATTERN.finditer(content))
    if len(debug_matches) != 1 or len(build_types_matches) != 1:
        raise SystemExit(
            "Unrecognized Flutter Android Gradle template. Expected exactly one "
            "Release debug-signing line and one buildTypes block; refusing to guess."
        )

    if build_types_matches[0].group("indent") != "    ":
        raise SystemExit("Unexpected Android DSL indentation; refusing to guess.")

    configured = (
        content[: build_types_matches[0].start()]
        + SIGNING_BLOCK
        + content[build_types_matches[0].start() :]
    )
    configured = DEBUG_SIGNING_PATTERN.sub(
        lambda match: match.group("indent")
        + 'signingConfig = signingConfigs.getByName("metraRelease")',
        configured,
        count=1,
    )
    configured = LEGACY_DEBUG_SIGNING_COMMENTS.sub("", configured)

    missing = [marker for marker in REQUIRED_MARKERS if marker not in configured]
    if missing:
        raise SystemExit(
            "Generated Android Release signing block is missing required markers: "
            + ", ".join(missing)
        )
    if DEBUG_SIGNING_PATTERN.search(configured):
        raise SystemExit("Android Release debug signing fallback was not removed")

    path.write_text(configured, encoding="utf-8")
    return True


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("gradle_file", type=Path)
    args = parser.parse_args()
    changed = configure(args.gradle_file)
    print(
        "Configured Android Release to require an explicit METRA signing identity."
        if changed
        else "Android Release already requires an explicit METRA signing identity."
    )


if __name__ == "__main__":
    main()
