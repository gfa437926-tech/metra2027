import json
import tempfile
import unittest
from pathlib import Path

from check_android_api21_compatibility import configure_app_min_sdk, check_plugins


class AndroidApi21CompatibilityTests(unittest.TestCase):
    def test_configures_kotlin_gradle_min_sdk(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "build.gradle.kts"
            path.write_text("defaultConfig {\n    minSdk = flutter.minSdkVersion\n}\n")
            configure_app_min_sdk(path)
            self.assertIn("minSdk = 21", path.read_text())

    def test_configures_groovy_gradle_min_sdk(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "build.gradle"
            path.write_text("defaultConfig {\n        minSdkVersion flutter.minSdkVersion\n}\n")
            configure_app_min_sdk(path)
            self.assertIn("minSdkVersion 21", path.read_text())

    def test_rejects_plugin_min_sdk_above_21(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plugin = root / "plugin" / "android"
            plugin.mkdir(parents=True)
            (plugin / "build.gradle").write_text("android { defaultConfig { minSdk = 23 } }")
            (root / ".flutter-plugins-dependencies").write_text(json.dumps({
                "plugins": {"android": [{"name": "plugin", "path": str(root / "plugin")}]}
            }))
            errors = check_plugins(root)
            self.assertTrue(any("requires Android API 23" in error for error in errors))

    def test_accepts_inline_min_sdk_21_and_rejects_inline_min_sdk_24(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plugin = root / "plugin" / "android"
            plugin.mkdir(parents=True)
            gradle = plugin / "build.gradle"
            metadata = root / ".flutter-plugins-dependencies"
            metadata.write_text(json.dumps({
                "plugins": {"android": [{"name": "plugin", "path": str(root / "plugin")}]}
            }))

            gradle.write_text("android { defaultConfig { minSdk = 21 } }")
            self.assertEqual(check_plugins(root), [])

            gradle.write_text("android { defaultConfig { minSdk = 24 } }")
            errors = check_plugins(root)
            self.assertTrue(any("requires Android API 24" in error for error in errors))


if __name__ == "__main__":
    unittest.main()
