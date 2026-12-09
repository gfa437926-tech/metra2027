#!/usr/bin/env python3
"""Fail the Web build if Flutter's CanvasKit runtime is not bundled locally."""

from pathlib import Path
import sys


def main() -> int:
    build = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("build/web")
    bootstrap = build / "flutter_bootstrap.js"
    index = build / "index.html"
    canvaskit_js = build / "canvaskit" / "canvaskit.js"
    canvaskit_wasm = build / "canvaskit" / "canvaskit.wasm"

    required = (bootstrap, index, canvaskit_js, canvaskit_wasm)
    missing = [str(path) for path in required if not path.is_file()]
    if missing:
        print("Missing bundled Web runtime files: " + ", ".join(missing), file=sys.stderr)
        return 1

    bootstrap_text = bootstrap.read_text(encoding="utf-8")
    index_text = index.read_text(encoding="utf-8")
    if 'canvasKitBaseUrl: "canvaskit/"' not in bootstrap_text:
        print("Flutter Web must explicitly load CanvasKit from the bundled canvaskit/ directory.", file=sys.stderr)
        return 1
    if "flutter_bootstrap.js" not in index_text:
        print("Web index does not load the local Flutter bootstrap.", file=sys.stderr)
        return 1

    print("Flutter Web CanvasKit and bootstrap are bundled locally.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
