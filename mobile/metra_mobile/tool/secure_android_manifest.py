#!/usr/bin/env python3
"""Disable Android app backup so encrypted Keystore-bound values are not restored alone."""

from pathlib import Path
import sys


def harden_manifest(path: Path) -> None:
    content = path.read_text(encoding="utf-8")
    start = content.find("<application")
    if start < 0:
        raise SystemExit("AndroidManifest.xml has no <application> element")
    end = content.find(">", start)
    if end < 0:
        raise SystemExit("AndroidManifest.xml has an unterminated <application> element")

    tag = content[start:end]
    marker = 'android:allowBackup="'
    if marker in tag:
        prefix, remainder = tag.split(marker, 1)
        old_value, separator, suffix = remainder.partition('"')
        if not separator:
            raise SystemExit("Malformed android:allowBackup attribute")
        tag = prefix + marker + "false" + '"' + suffix
    else:
        tag += ' android:allowBackup="false"'

    hardened = content[:start] + tag + content[end:]
    if 'android:allowBackup="false"' not in hardened:
        raise SystemExit("Failed to disable Android app backup")
    path.write_text(hardened, encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: secure_android_manifest.py <AndroidManifest.xml>")
    manifest_path = Path(sys.argv[1])
    if not manifest_path.is_file():
        raise SystemExit(f"Manifest not found: {manifest_path}")
    harden_manifest(manifest_path)
    print("Android app backup disabled for Keystore-bound secure storage.")
