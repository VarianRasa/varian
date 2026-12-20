"""Run browser tests with Flutter 3.44.8's Windows path handling corrected locally."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from urllib.parse import urljoin


def main() -> int:
    flutter = shutil.which("flutter")
    if not flutter or os.name != "nt" or not sys.argv[1:]:
        raise SystemExit("On Windows use python tool/test_web_windows.py test/path_test.dart")
    sdk = Path(flutter).resolve().parents[1]
    tools = sdk / "packages/flutter_tools"
    config = tools / ".dart_tool/package_config.json"
    packages = json.loads(config.read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory(prefix="varian-web-") as tmp:
        root = Path(tmp)
        shutil.copytree(tools / "lib", root / "lib")
        for package in packages["packages"]:
            package["rootUri"] = (
                root.as_uri() + "/"
                if package["name"] == "flutter_tools"
                else urljoin(config.as_uri(), package["rootUri"])
            )
        local = root / "package_config.json"
        local.write_text(json.dumps(packages), encoding="utf-8")
        handler = root / "lib/src/test/flutter_web_platform.dart"
        source = handler.read_text(encoding="utf-8")
        # URL paths and selectors injected into JavaScript need forward slashes.
        for name in ("fullPath", "path"):
            original = f"final String {name} = _fileSystem.path.fromUri(request.url);"
            if source.count(original) != 1:
                raise SystemExit("Flutter runner changed. Review the Windows workaround.")
            source = source.replace(original, f"final String {name} = request.url.path;")
        handler.write_text(source, encoding="utf-8")
        return subprocess.call(
            [
                sdk / "bin/cache/dart-sdk/bin/dart.exe",
                f"--packages={local}",
                tools / "bin/flutter_tools.dart",
                "test",
                "--platform",
                "chrome",
                "--no-pub",
                "-r",
                "expanded",
                *sys.argv[1:],
            ],
            env={**os.environ, "FLUTTER_ROOT": str(sdk)},
        )


if __name__ == "__main__":
    sys.exit(main())
