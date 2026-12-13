#!/usr/bin/env python3
"""Harden Android manifests for METRA production and local development."""

from pathlib import Path
import sys


def _set_boolean_attribute(tag: str, name: str, value: str) -> str:
    marker = f'android:{name}="'
    if marker in tag:
        prefix, remainder = tag.split(marker, 1)
        _, separator, suffix = remainder.partition('"')
        if not separator:
            raise SystemExit(f"Malformed android:{name} attribute")
        return prefix + marker + value + '"' + suffix

    # Preserve self-closing tags while inserting the attribute before the slash.
    trimmed = tag.rstrip()
    closing = ""
    if trimmed.endswith("/"):
        trimmed = trimmed[:-1].rstrip()
        closing = " /"
    return trimmed + f' android:{name}="{value}"' + closing


def _application_tag(content: str) -> tuple[int, int]:
    application_start = content.find("<application")
    if application_start < 0:
        raise SystemExit("AndroidManifest.xml has no <application> element")
    application_end = content.find(">", application_start)
    if application_end < 0:
        raise SystemExit("AndroidManifest.xml has an unterminated <application> element")
    return application_start, application_end


def harden_manifest(path: Path) -> None:
    """Keep release cleartext disabled and backups disabled."""
    content = path.read_text(encoding="utf-8")
    manifest_start = content.find("<manifest")
    if manifest_start < 0:
        raise SystemExit("AndroidManifest.xml has no <manifest> element")
    manifest_end = content.find(">", manifest_start)
    if manifest_end < 0:
        raise SystemExit("AndroidManifest.xml has an unterminated <manifest> element")

    if "android.permission.INTERNET" not in content:
        content = (
            content[: manifest_end + 1]
            + '\n    <uses-permission android:name="android.permission.INTERNET" />'
            + content[manifest_end + 1 :]
        )

    application_start, application_end = _application_tag(content)
    tag = content[application_start:application_end]
    tag = _set_boolean_attribute(tag, "allowBackup", "false")
    tag = _set_boolean_attribute(tag, "usesCleartextTraffic", "false")
    hardened = content[:application_start] + tag + content[application_end:]

    if "android.permission.INTERNET" not in hardened:
        raise SystemExit("Failed to add Android INTERNET permission")
    if 'android:allowBackup="false"' not in hardened:
        raise SystemExit("Failed to disable Android app backup")
    if 'android:usesCleartextTraffic="false"' not in hardened:
        raise SystemExit("Failed to disable Android cleartext traffic")
    path.write_text(hardened, encoding="utf-8")


def allow_debug_loopback_http(path: Path) -> None:
    """Allow HTTP in debug builds; ApiConfig separately restricts local mode to loopback."""
    content = path.read_text(encoding="utf-8")
    manifest_start = content.find("<manifest")
    if manifest_start < 0:
        raise SystemExit("Debug AndroidManifest.xml has no <manifest> element")
    manifest_end = content.find(">", manifest_start)
    if manifest_end < 0:
        raise SystemExit("Debug AndroidManifest.xml has an unterminated <manifest> element")

    application_start = content.find("<application")
    if application_start < 0:
        closing_manifest = content.rfind("</manifest>")
        if closing_manifest < 0:
            raise SystemExit("Debug AndroidManifest.xml has no closing </manifest> element")
        application = '\n    <application android:usesCleartextTraffic="true" />\n'
        content = content[:closing_manifest] + application + content[closing_manifest:]
    else:
        application_start, application_end = _application_tag(content)
        tag = content[application_start:application_end]
        tag = _set_boolean_attribute(tag, "usesCleartextTraffic", "true")
        content = content[:application_start] + tag + content[application_end:]

    if 'android:usesCleartextTraffic="true"' not in content:
        raise SystemExit("Failed to enable debug-only cleartext traffic")
    path.write_text(content, encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3):
        raise SystemExit(
            "Usage: secure_android_manifest.py <main-AndroidManifest.xml> "
            "[<debug-AndroidManifest.xml>]"
        )
    main_manifest = Path(sys.argv[1])
    if not main_manifest.is_file():
        raise SystemExit(f"Manifest not found: {main_manifest}")
    harden_manifest(main_manifest)

    if len(sys.argv) == 3:
        debug_manifest = Path(sys.argv[2])
        if not debug_manifest.is_file():
            raise SystemExit(f"Debug manifest not found: {debug_manifest}")
        allow_debug_loopback_http(debug_manifest)
        print(
            "Android release cleartext traffic disabled; debug HTTP enabled "
            "for the loopback-only local API configuration."
        )
    else:
        print("Android network access enabled; backups and release cleartext traffic disabled.")
