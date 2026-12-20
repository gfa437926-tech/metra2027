#!/usr/bin/env python3
"""Enforce Android API 21 minSdk in the app and resolved Android plugins."""
from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ANDROID_NS = "{http://schemas.android.com/apk/res/android}"


def configure_app_min_sdk(gradle_file: Path) -> None:
    text = gradle_file.read_text(encoding="utf-8")
    if gradle_file.name.endswith(".kts"):
        pattern = r"(?m)^(\s*)minSdk\s*=\s*flutter\.minSdkVersion\s*$"
        replacement = r"\g<1>minSdk = 21"
    else:
        pattern = r"(?m)^(\s*)minSdkVersion\s+flutter\.minSdkVersion\s*$"
        replacement = r"\g<1>minSdkVersion 21"

    text, count = re.subn(pattern, replacement, text)
    if count == 0:
        explicit = re.search(
            r"(?m)^\s*(?:minSdk\s*=\s*21|minSdkVersion\s+21)\s*$", text
        )
        if explicit is None:
            raise ValueError(
                f"Could not safely set minSdk=21 in generated {gradle_file.name}"
            )
    elif count != 1:
        raise ValueError(f"Expected one minSdk declaration in {gradle_file}")
    gradle_file.write_text(text, encoding="utf-8")


def _numeric_min_sdk_from_gradle(path: Path) -> list[int]:
    text = path.read_text(encoding="utf-8", errors="replace")
    values: list[int] = []
    patterns = (
        # Gradle commonly nests minSdk inside defaultConfig on the same line.
        # Do not anchor at line start: both Groovy and Kotlin DSL permit inline blocks.
        r"(?<![A-Za-z0-9_])minSdk(?:Version)?\s*(?:=\s*)?(\d+)\b",
        r"(?<![A-Za-z0-9_])minSdkVersion\s*\(\s*(\d+)\s*\)",
    )
    for pattern in patterns:
        values.extend(int(value) for value in re.findall(pattern, text))
    return values


def check_plugins(project_root: Path) -> list[str]:
    metadata = project_root / ".flutter-plugins-dependencies"
    if not metadata.is_file():
        return ["Flutter plugin metadata is missing; run flutter pub get first."]

    data = json.loads(metadata.read_text(encoding="utf-8"))
    plugins = data.get("plugins", {}).get("android", [])
    errors: list[str] = []
    for plugin in plugins:
        name = str(plugin.get("name", "unknown"))
        package_root = Path(plugin.get("path", ""))
        android_dir = package_root / "android"
        if not android_dir.is_dir():
            continue

        gradle_files = [
            path for path in (
                android_dir / "build.gradle",
                android_dir / "build.gradle.kts",
            ) if path.is_file()
        ]
        for gradle_file in gradle_files:
            for value in _numeric_min_sdk_from_gradle(gradle_file):
                if value > 21:
                    errors.append(
                        f"{name} requires Android API {value} in {gradle_file}"
                    )

        manifest = android_dir / "src" / "main" / "AndroidManifest.xml"
        if manifest.is_file():
            try:
                root = ET.parse(manifest).getroot()
                uses_sdk = root.find("uses-sdk")
                if uses_sdk is not None:
                    value = uses_sdk.get(ANDROID_NS + "minSdkVersion")
                    if value and value.isdigit() and int(value) > 21:
                        errors.append(
                            f"{name} manifest requires Android API {value}"
                        )
            except ET.ParseError as error:
                errors.append(f"{name} has an invalid Android manifest: {error}")
    return errors


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    gradle = root / "android" / "app" / "build.gradle.kts"
    if not gradle.is_file():
        gradle = root / "android" / "app" / "build.gradle"
    if not gradle.is_file():
        print("Generated Android app Gradle file is missing.", file=sys.stderr)
        return 2

    try:
        configure_app_min_sdk(gradle)
        errors = check_plugins(root)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"Android API 21 compatibility check failed: {error}", file=sys.stderr)
        return 2

    if errors:
        print("Android API 21 dependency incompatibilities:", file=sys.stderr)
        for error in errors:
            print(f" - {error}", file=sys.stderr)
        return 1

    print(f"Android app minSdk is explicitly 21: {gradle}")
    print("Resolved Android plugin manifests/Gradle files declare no minSdk above 21.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
