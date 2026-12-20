import tempfile
import unittest
from pathlib import Path

from configure_android_release_signing import configure

TEMPLATE = '''plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.metra2027.mobile"
    buildTypes {
        release {
            // TODO: Add your own unique signing config for the release build.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
'''


class ConfigureAndroidReleaseSigningTests(unittest.TestCase):
    def test_replaces_debug_release_signing_with_explicit_environment_config(self):
        with tempfile.TemporaryDirectory() as directory:
            gradle = Path(directory) / "build.gradle.kts"
            gradle.write_text(TEMPLATE, encoding="utf-8")

            changed = configure(gradle)
            result = gradle.read_text(encoding="utf-8")

            self.assertTrue(changed)
            self.assertNotIn('signingConfigs.getByName("debug")', result)
            self.assertIn('signingConfigs.getByName("metraRelease")', result)
            for name in (
                "METRA_ANDROID_SIGNING_STORE_FILE",
                "METRA_ANDROID_SIGNING_STORE_PASSWORD",
                "METRA_ANDROID_SIGNING_KEY_ALIAS",
                "METRA_ANDROID_SIGNING_KEY_PASSWORD",
                "METRA_ANDROID_SIGNING_STORE_TYPE",
            ):
                self.assertIn(name, result)

    def test_is_idempotent(self):
        with tempfile.TemporaryDirectory() as directory:
            gradle = Path(directory) / "build.gradle.kts"
            gradle.write_text(TEMPLATE, encoding="utf-8")
            self.assertTrue(configure(gradle))
            first = gradle.read_text(encoding="utf-8")
            self.assertFalse(configure(gradle))
            self.assertEqual(first, gradle.read_text(encoding="utf-8"))

    def test_fails_closed_when_flutter_template_changes(self):
        with tempfile.TemporaryDirectory() as directory:
            gradle = Path(directory) / "build.gradle.kts"
            gradle.write_text("plugins { }\\nandroid { buildTypes { release { } } }\\n", encoding="utf-8")
            with self.assertRaises(SystemExit):
                configure(gradle)

    def test_rejects_an_incomplete_existing_metra_signing_block(self):
        with tempfile.TemporaryDirectory() as directory:
            gradle = Path(directory) / "build.gradle.kts"
            gradle.write_text(
                'android { signingConfigs { } buildTypes { release { '
                'signingConfig = signingConfigs.getByName("metraRelease") } } }\\n',
                encoding="utf-8",
            )
            with self.assertRaises(SystemExit):
                configure(gradle)


if __name__ == "__main__":
    unittest.main()
