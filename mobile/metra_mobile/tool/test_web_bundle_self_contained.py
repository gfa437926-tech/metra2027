import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).with_name("check_web_bundle_self_contained.py")
SPEC = importlib.util.spec_from_file_location("web_bundle_policy", SCRIPT)
POLICY = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(POLICY)


class WebBundleSelfContainedTests(unittest.TestCase):
    def create_bundle(self, root: Path) -> None:
        (root / "canvaskit").mkdir()
        (root / "flutter_bootstrap.js").write_text(
            'canvasKitBaseUrl: "canvaskit/"', encoding="utf-8"
        )
        (root / "index.html").write_text(
            '<script src="flutter_bootstrap.js"></script>', encoding="utf-8"
        )
        (root / "canvaskit" / "canvaskit.js").write_text(
            "// bundled renderer", encoding="utf-8"
        )
        (root / "canvaskit" / "canvaskit.wasm").write_bytes(b"wasm")

    def run_check(self, root: Path) -> int:
        with patch("sys.argv", ["check_web_bundle_self_contained.py", str(root)]):
            return POLICY.main()

    def test_accepts_complete_locally_bundled_renderer(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.create_bundle(root)
            self.assertEqual(0, self.run_check(root))

    def test_rejects_missing_canvas_kit_runtime_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.create_bundle(root)
            (root / "canvaskit" / "canvaskit.wasm").unlink()
            self.assertEqual(1, self.run_check(root))

    def test_rejects_missing_canvas_kit_javascript(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.create_bundle(root)
            (root / "canvaskit" / "canvaskit.js").unlink()
            self.assertEqual(1, self.run_check(root))

    def test_rejects_non_local_canvas_kit_base_url(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.create_bundle(root)
            bootstrap = root / "flutter_bootstrap.js"
            bootstrap.write_text(
                'canvasKitBaseUrl: "https://cdn.example.test/canvaskit/"',
                encoding="utf-8",
            )
            self.assertEqual(1, self.run_check(root))

    def test_rejects_remote_renderer_cdn_in_bootstrap(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.create_bundle(root)
            bootstrap = root / "flutter_bootstrap.js"
            bootstrap.write_text(
                bootstrap.read_text(encoding="utf-8")
                + " https://www.gstatic.com/flutter-canvaskit/renderer.js",
                encoding="utf-8",
            )
            self.assertEqual(1, self.run_check(root))

    def test_rejects_remote_renderer_cdn_in_index(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.create_bundle(root)
            index = root / "index.html"
            index.write_text(
                index.read_text(encoding="utf-8")
                + " https://storage.googleapis.com/flutter_infra_release/renderer.js",
                encoding="utf-8",
            )
            self.assertEqual(1, self.run_check(root))


if __name__ == "__main__":
    unittest.main()
