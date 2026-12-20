#!/usr/bin/env python3
"""Harden the generated Android manifest for METRA's network and secure storage."""

from pathlib import Path
import sys


def _set_attribute(tag: str, name: str, value: str) -> str:
    marker = f'android:{name}="'
    if marker in tag:
        prefix, remainder = tag.split(marker, 1)
        _, separator, suffix = remainder.partition('"')
        if not separator:
            raise SystemExit(f"Malformed android:{name} attribute")
        return prefix + marker + value + '"' + suffix
    return tag + f' android:{name}="{value}"'


def _set_boolean_attribute(tag: str, name: str, value: str) -> str:
    return _set_attribute(tag, name, value)


def harden_manifest(path: Path) -> None:
    content = path.read_text(encoding="utf-8")
    manifest_start = content.find("<manifest")
    if manifest_start < 0:
        raise SystemExit("AndroidManifest.xml has no <manifest> element")
    manifest_end = content.find(">", manifest_start)
    if manifest_end < 0:
        raise SystemExit("AndroidManifest.xml has an unterminated <manifest> element")

    # Flutter's template may only declare INTERNET in debug/profile manifests.
    # Ensure the release manifest can reach the HTTPS API and map tile sources.
    if "android.permission.INTERNET" not in content:
        content = (
            content[: manifest_end + 1]
            + '\n    <uses-permission android:name="android.permission.INTERNET" />'
            + content[manifest_end + 1 :]
        )

    application_start = content.find("<application")
    if application_start < 0:
        raise SystemExit("AndroidManifest.xml has no <application> element")
    application_end = content.find(">", application_start)
    if application_end < 0:
        raise SystemExit("AndroidManifest.xml has an unterminated <application> element")

    tag = content[application_start:application_end]
    tag = _set_attribute(tag, "label", "METRA 2027")
    tag = _set_boolean_attribute(tag, "allowBackup", "false")
    tag = _set_boolean_attribute(tag, "usesCleartextTraffic", "false")
    hardened = content[:application_start] + tag + content[application_end:]

    if "android.permission.INTERNET" not in hardened:
        raise SystemExit("Failed to add Android INTERNET permission")
    if 'android:label="METRA 2027"' not in hardened:
        raise SystemExit("Failed to set the METRA application label")
    if 'android:allowBackup="false"' not in hardened:
        raise SystemExit("Failed to disable Android app backup")
    if 'android:usesCleartextTraffic="false"' not in hardened:
        raise SystemExit("Failed to disable Android cleartext traffic")
    path.write_text(hardened, encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: secure_android_manifest.py <AndroidManifest.xml>")
    manifest_path = Path(sys.argv[1])
    if not manifest_path.is_file():
        raise SystemExit(f"Manifest not found: {manifest_path}")
    harden_manifest(manifest_path)
    print("METRA 2027 app label set; network access enabled; backups and cleartext traffic disabled.")
