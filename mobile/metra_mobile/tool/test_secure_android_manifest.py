import tempfile
import unittest
from pathlib import Path
import xml.etree.ElementTree as ET

from secure_android_manifest import harden_manifest


class SecureAndroidManifestTests(unittest.TestCase):
    def test_enables_internet_and_disables_backup_and_cleartext(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<application android:name=".App" android:label="mobile" '
                'android:allowBackup="true" android:usesCleartextTraffic="true">'
                '</application></manifest>',
                encoding="utf-8",
            )
            harden_manifest(manifest)
            result = manifest.read_text(encoding="utf-8")
            self.assertIn('android:name=".App"', result)
            self.assertIn('android:label="METRA 2027"', result)
            self.assertNotIn('android:label="mobile"', result)
            self.assertIn('android:allowBackup="false"', result)
            self.assertIn('android:usesCleartextTraffic="false"', result)
            self.assertIn(
                '<uses-permission android:name="android.permission.INTERNET" />',
                result,
            )
            self.assertNotIn('android:allowBackup="true"', result)
            self.assertNotIn('android:usesCleartextTraffic="true"', result)
            root = ET.fromstring(result)
            android = "{http://schemas.android.com/apk/res/android}"
            application = root.find("application")
            self.assertIsNotNone(application)
            self.assertEqual(application.attrib[android + "allowBackup"], "false")
            self.assertEqual(application.attrib[android + "usesCleartextTraffic"], "false")
            internet = [
                node for node in root.findall("uses-permission")
                if node.attrib.get(android + "name") == "android.permission.INTERNET"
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
