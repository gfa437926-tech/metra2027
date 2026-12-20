import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from prepare_android_api21 import main


class PrepareAndroidApi21Tests(unittest.TestCase):
    def _pubspec(self) -> str:
        return """name: metra_mobile
dependencies:
  flutter:
    sdk: flutter
  supabase_flutter: 2.18.2
  flutter_secure_storage: 10.3.4
  shared_preferences: ^2.5.6
  flutter_map: ^8.2.1
"""

    def test_pins_only_the_isolated_checkout_and_removes_its_stale_lock(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            pubspec = root / "pubspec.yaml"
            lockfile = root / "pubspec.lock"
            original = self._pubspec()
            pubspec.write_text(original, encoding="utf-8")
            lockfile.write_text("stale isolated lock", encoding="utf-8")

            output = io.StringIO()
            with patch.object(sys, "argv", ["prepare_android_api21.py", str(root)]):
                with contextlib.redirect_stdout(output):
                    result = main()

            self.assertEqual(result, 0)
            rewritten = pubspec.read_text(encoding="utf-8")
            self.assertIn("supabase_flutter: 2.15.4", rewritten)
            self.assertIn("flutter_secure_storage: 9.2.4", rewritten)
            self.assertIn("shared_preferences: 2.5.3", rewritten)
            self.assertIn("flutter_map: ^8.2.1", rewritten)
            self.assertFalse(lockfile.exists())
            self.assertIn("normal repository pubspec.lock was not changed", output.getvalue())

    def test_rejects_dependency_version_drift_without_mutating_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            pubspec = root / "pubspec.yaml"
            lockfile = root / "pubspec.lock"
            original = self._pubspec().replace(
                "supabase_flutter: 2.18.2",
                "supabase_flutter: 2.19.0",
            )
            pubspec.write_text(original, encoding="utf-8")
            lockfile.write_text("keep this lock", encoding="utf-8")

            output = io.StringIO()
            with patch.object(sys, "argv", ["prepare_android_api21.py", str(root)]):
                with contextlib.redirect_stderr(output):
                    result = main()

            self.assertEqual(result, 1)
            self.assertEqual(pubspec.read_text(encoding="utf-8"), original)
            self.assertEqual(lockfile.read_text(encoding="utf-8"), "keep this lock")
            self.assertIn("Expected exactly one supabase_flutter", output.getvalue())

    def test_does_not_create_or_delete_files_when_pubspec_is_missing(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            output = io.StringIO()
            with patch.object(sys, "argv", ["prepare_android_api21.py", str(root)]):
                with contextlib.redirect_stderr(output):
                    result = main()

            self.assertEqual(result, 2)
            self.assertFalse((root / "pubspec.lock").exists())
            self.assertIn("pubspec.yaml not found", output.getvalue())


if __name__ == "__main__":
    unittest.main()
