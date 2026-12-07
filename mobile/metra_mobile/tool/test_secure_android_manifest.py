import tempfile
import unittest
from pathlib import Path

from secure_android_manifest import harden_manifest


class SecureAndroidManifestTests(unittest.TestCase):
    def test_disables_existing_backup_attribute_without_losing_other_attributes(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest><application android:name=".App" android:allowBackup="true"></application></manifest>',
                encoding="utf-8",
            )
            harden_manifest(manifest)
            result = manifest.read_text(encoding="utf-8")
            self.assertIn('android:name=".App"', result)
            self.assertIn('android:allowBackup="false"', result)
            self.assertNotIn('android:allowBackup="true"', result)

    def test_adds_backup_attribute_when_missing(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest><application android:name=".App"></application></manifest>',
                encoding="utf-8",
            )
            harden_manifest(manifest)
            self.assertIn(
                'android:allowBackup="false"',
                manifest.read_text(encoding="utf-8"),
            )

    def test_rejects_manifest_without_application_element(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text("<manifest />", encoding="utf-8")
            with self.assertRaises(SystemExit):
                harden_manifest(manifest)


if __name__ == "__main__":
    unittest.main()
