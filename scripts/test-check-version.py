"""Run the real version checker with read-only, non-executable metadata on a path with spaces."""
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


class VersionCheckTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="Echo version ")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        repo = Path(__file__).resolve().parents[1]
        for name in ("scripts/check-version.py", "scripts/echo-version.sh", "Makefile"):
            dest = self.root / name
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(repo / name, dest)
            dest.chmod(0o444)
        self.files = {
            "project.yml": 'MARKETING_VERSION: "0.1.1"\nCURRENT_PROJECT_VERSION: "6"\n',
            "site/package.json": '{"version": "0.1.1"}',
            "BrowserExtension/WebExtension/package.json": '{"version": "0.1.1"}',
            "Version.md": ("| 版本 | Build | 日期 | 主要变化 |\n| --- | ---: | --- | --- |\n"
                           "| 0.1.1 | 6 | 2026-12-24 | 修复 |\n| 0.1.0 | 5 | 2026-12-23 | 首版 |\n"),
            "CHANGELOG.md": ("# Echo\n## 0.1.1 — 2026-12-24\n- 修复问题\n## 0.1.0 — 2026-12-23\n"
                             "- 首版\n# Upstream\n## 0.1.1 — 2024-01-01\n- Older release\n"),
        }
        for name, data in self.files.items():
            dest = self.root / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text(data, encoding="utf-8")

    def check(self):
        return subprocess.run([sys.executable, self.root / "scripts/check-version.py"],
                              text=True, capture_output=True)

    def test_read_only_version_helper(self):
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Echo 0.1.1 Build 6, 2 version records", result.stdout)

    @unittest.skipUnless(shutil.which("make"), "make is not installed")
    def test_make_version(self):
        result = subprocess.run(["make", "version"], cwd=self.root, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "Echo v0.1.1 Build 6", result.stderr)

    @unittest.skipUnless(shutil.which("make"), "make is not installed")
    def test_make_rejects_missing_build(self):
        (self.root / "project.yml").write_text('MARKETING_VERSION: "0.1.1"\n')
        result = subprocess.run(["make", "version"], cwd=self.root, text=True, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("Echo v", result.stdout)

    def test_reject_drift(self):
        for name, old, new in (
            ("project.yml", '"6"', '"7"'),
            ("site/package.json", "0.1.1", "0.1.2"),
            ("BrowserExtension/WebExtension/package.json", "0.1.1", "0.1.2"),
            ("Version.md", "| 修复 |", "|  |"),
            ("Version.md", "0.1.0 | 5", "0.1.0 | 6"),
            ("CHANGELOG.md", "2026-12-24", "2026-12-23"),
            ("CHANGELOG.md", "- 修复问题", ""),
        ):
            with self.subTest(file=name, change=old):
                path = self.root / name
                path.write_text(self.files[name].replace(old, new), encoding="utf-8")
                result = self.check()
                path.write_text(self.files[name], encoding="utf-8")
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn("Version.md" if name == "project.yml" else name, result.stderr)


if __name__ == "__main__":
    unittest.main()
