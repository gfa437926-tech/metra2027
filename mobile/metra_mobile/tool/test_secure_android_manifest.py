import tempfile
import unittest
from pathlib import Path
import xml.etree.ElementTree as ET

from secure_android_manifest import allow_debug_loopback_http, harden_manifest


ANDROID = "{http://schemas.android.com/apk/res/android}"
TOOLS = "{http://schemas.android.com/tools}"


class SecureAndroidManifestTests(unittest.TestCase):
    def test_enables_internet_and_disables_backup_and_cleartext(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<application android:name=".App" '
                'android:allowBackup="true" android:usesCleartextTraffic="true">'
                '</application></manifest>',
                encoding="utf-8",
            )
            harden_manifest(manifest)
            result = manifest.read_text(encoding="utf-8")
            self.assertIn('android:name=".App"', result)
            self.assertIn('android:label="METRA"', result)
            self.assertIn('android:allowBackup="false"', result)
            self.assertIn('android:usesCleartextTraffic="false"', result)
            self.assertIn(
                '<uses-permission android:name="android.permission.INTERNET" />',
                result,
            )
            self.assertNotIn('android:allowBackup="true"', result)
            self.assertNotIn('android:usesCleartextTraffic="true"', result)
            root = ET.fromstring(result)
            application = root.find("application")
            self.assertIsNotNone(application)
            self.assertEqual(application.attrib[ANDROID + "label"], "METRA")
            self.assertEqual(application.attrib[ANDROID + "allowBackup"], "false")
            self.assertEqual(application.attrib[ANDROID + "usesCleartextTraffic"], "false")
            internet = [
                node for node in root.findall("uses-permission")
                if node.attrib.get(ANDROID + "name") == "android.permission.INTERNET"
            ]
            self.assertEqual(len(internet), 1)

    def test_does_not_duplicate_existing_internet_permission(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<uses-permission android:name="android.permission.INTERNET" />'
                '<application></application></manifest>',
                encoding="utf-8",
            )
            harden_manifest(manifest)
            result = manifest.read_text(encoding="utf-8")
            self.assertEqual(result.count("android.permission.INTERNET"), 1)
            ET.fromstring(result)

    def test_debug_manifest_allows_http_without_weakening_release_manifest(self):
        with tempfile.TemporaryDirectory() as directory:
            main_manifest = Path(directory) / "main.xml"
            debug_manifest = Path(directory) / "debug.xml"
            main_manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<application android:usesCleartextTraffic="true" />'
                '</manifest>',
                encoding="utf-8",
            )
            debug_manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<uses-permission android:name="android.permission.INTERNET" />'
                '</manifest>',
                encoding="utf-8",
            )

            harden_manifest(main_manifest)
            allow_debug_loopback_http(debug_manifest)

            main_root = ET.parse(main_manifest).getroot()
            debug_root = ET.parse(debug_manifest).getroot()
            self.assertEqual(
                main_root.find("application").attrib[ANDROID + "usesCleartextTraffic"],
                "false",
            )
            debug_application = debug_root.find("application")
            self.assertEqual(
                debug_application.attrib[ANDROID + "usesCleartextTraffic"],
                "true",
            )
            self.assertEqual(
                debug_application.attrib[TOOLS + "replace"],
                "android:usesCleartextTraffic",
            )

    def test_debug_manifest_updates_existing_application_element(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "debug.xml"
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<application android:name=".DebugApp" />'
                '</manifest>',
                encoding="utf-8",
            )
            allow_debug_loopback_http(manifest)
            root = ET.parse(manifest).getroot()
            app = root.find("application")
            self.assertEqual(app.attrib[ANDROID + "name"], ".DebugApp")
            self.assertEqual(app.attrib[ANDROID + "usesCleartextTraffic"], "true")
            self.assertEqual(
                app.attrib[TOOLS + "replace"],
                "android:usesCleartextTraffic",
            )

    def test_rejects_manifest_without_application_element(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android" />',
                encoding="utf-8",
            )
            with self.assertRaises(SystemExit):
                harden_manifest(manifest)


if __name__ == "__main__":
    unittest.main()
