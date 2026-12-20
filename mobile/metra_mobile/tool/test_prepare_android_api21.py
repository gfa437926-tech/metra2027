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

    def _write_sources(self, root: Path) -> dict[str, str]:
        sources = {
            "lib/core/security/metra_local_secure_store.dart": (
                "const AndroidOptions(\n"
                "            migrateWithBackup: true,\n"
                "            resetOnError: false,\n"
                ");\n"
            ),
            "lib/core/widgets/metra_observation_form.dart": (
                "DropdownButtonFormField<String>(\n"
                "        initialValue: _choices[field.id],\n"
                ");\n"
            ),
            "lib/features/account/registration_request_screen.dart": (
                "DropdownButtonFormField<String>(\n"
                "                      initialValue: _roleCode,\n"
                ");\n"
            ),
        }
        for relative, contents in sources.items():
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(contents, encoding="utf-8")
        return sources

    def test_pins_and_adapts_only_the_isolated_checkout(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            pubspec = root / "pubspec.yaml"
            lockfile = root / "pubspec.lock"
            original = self._pubspec()
            pubspec.write_text(original, encoding="utf-8")
            lockfile.write_text("stale isolated lock", encoding="utf-8")
            source_originals = self._write_sources(root)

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

            secure = (root / "lib/core/security/metra_local_secure_store.dart").read_text()
            self.assertNotIn("migrateWithBackup", secure)
            self.assertIn("resetOnError: false", secure)
            form = (root / "lib/core/widgets/metra_observation_form.dart").read_text()
            self.assertIn("value: _choices[field.id]", form)
            registration = (root / "lib/features/account/registration_request_screen.dart").read_text()
            self.assertIn("value: _roleCode", registration)
            self.assertIn("normal repository pubspec.yaml, pubspec.lock, and Dart sources were not changed", output.getvalue())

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
            source_originals = self._write_sources(root)

            output = io.StringIO()
            with patch.object(sys, "argv", ["prepare_android_api21.py", str(root)]):
                with contextlib.redirect_stderr(output):
                    result = main()

            self.assertEqual(result, 1)
            self.assertEqual(pubspec.read_text(encoding="utf-8"), original)
            self.assertEqual(lockfile.read_text(encoding="utf-8"), "keep this lock")
            self.assertIn("Expected exactly one supabase_flutter", output.getvalue())
            for relative, expected in source_originals.items():
                self.assertEqual((root / relative).read_text(), expected)

    def test_rejects_missing_compatibility_anchor_without_mutating_any_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            pubspec = root / "pubspec.yaml"
            lockfile = root / "pubspec.lock"
            original = self._pubspec()
            pubspec.write_text(original, encoding="utf-8")
            lockfile.write_text("keep this lock", encoding="utf-8")
            source_originals = self._write_sources(root)
            bad_path = root / "lib/core/widgets/metra_observation_form.dart"
            bad_path.write_text("DropdownButtonFormField<String>();\n", encoding="utf-8")

            output = io.StringIO()
            with patch.object(sys, "argv", ["prepare_android_api21.py", str(root)]):
                with contextlib.redirect_stderr(output):
                    result = main()

            self.assertEqual(result, 1)
            self.assertEqual(pubspec.read_text(), original)
            self.assertEqual(lockfile.read_text(), "keep this lock")
            self.assertIn("compatibility anchor", output.getvalue())
            self.assertEqual(
                (root / "lib/core/security/metra_local_secure_store.dart").read_text(),
                source_originals["lib/core/security/metra_local_secure_store.dart"],
            )
            self.assertEqual(
                bad_path.read_text(),
                "DropdownButtonFormField<String>();\n",
            )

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
