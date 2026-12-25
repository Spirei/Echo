"""Exercise the real version checker in source archives and temporary Git repositories."""
import os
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
        # Never inherit a caller's Git directory, index, signing settings or hooks.
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        repo = Path(__file__).resolve().parents[1]
        for name in ("scripts/check-version.py", "scripts/echo-version.sh", "Makefile"):
            dest = self.root / name
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(repo / name, dest)
            dest.chmod(0o444)
        self.files = {
            "README.md": '<a href="Version.md">Versions</a> · <a href="CHANGELOG.md">Notes</a>',
            "README.zh-Hans.md": '[版本](./Version.md) · [详情](CHANGELOG.md)',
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

    def check(self, *args):
        return subprocess.run([sys.executable, self.root / "scripts/check-version.py", *args],
                              text=True, capture_output=True, env=self.env)

    def commit_base(self, *files):
        def git(*args):
            return subprocess.check_output(["git", *args], cwd=self.root, text=True, env=self.env)

        git("init", "-q", "--template=")
        git("add", "--", *files)
        git("-c", "user.name=Echo test", "-c", "user.email=echo@example.invalid", "commit", "-qm", "Base")
        return git("rev-parse", "HEAD").strip()

    @unittest.skipUnless(shutil.which("git"), "git is not installed")
    def test_first_ledger_and_invalid_bases(self):
        base = self.commit_base("CHANGELOG.md")
        result = self.check("--base", base)
        self.assertEqual(result.returncode, 0, result.stderr)
        for invalid in ("HEAD", base[:8], "0" * 40):
            with self.subTest(base=invalid):
                self.assertNotEqual(self.check("--base", invalid).returncode, 0)

    @unittest.skipUnless(shutil.which("git"), "git is not installed")
    def test_preserve_history(self):
        base = self.commit_base("Version.md", "CHANGELOG.md")
        unchanged = self.check("--base", base)
        self.assertEqual(unchanged.returncode, 0, unchanged.stderr)

        # A single push may include multiple versions, skipped Build numbers and wording fixes.
        for name in ("project.yml", "site/package.json", "BrowserExtension/WebExtension/package.json"):
            data = self.files[name].replace("0.1.1", "0.1.3").replace('"6"', '"9"')
            (self.root / name).write_text(data, encoding="utf-8")
        old_row = "| 0.1.1 | 6 | 2026-12-24 | 修复说明 |\n"
        old_notes = "## 0.1.1 — 2026-12-24\n- 更正说明\n"
        ledger = self.files["Version.md"].split("| 0.1.1")[0] + (
            "| 0.1.3 | 9 | 2026-12-25 | 改进 |\n| 0.1.2 | 8 | 2026-12-25 | 修复 |\n"
            + old_row + "| 0.1.0 | 5 | 2026-12-23 | 首版 |\n")
        notes = ("# Echo\n## 0.1.3 — 2026-12-25\n- 改进\n## 0.1.2 — 2026-12-25\n- 修复\n"
                 + old_notes + "## 0.1.0" + self.files["CHANGELOG.md"].split("## 0.1.0", 1)[1])
        for label, rows, details, error in (
            ("prepend", ledger, notes, None),
            ("drop both", ledger.replace(old_row, ""), notes.replace(old_notes, ""), "Version.md"),
            ("renumber", ledger.replace("| 6 |", "| 7 |"), notes, "Version.md"),
            ("redate", ledger.replace("12-24", "12-23"), notes.replace("12-24", "12-23"), "Version.md"),
            ("drop upstream", ledger, notes.split("# Upstream")[0], "CHANGELOG.md"),
            ("edit upstream", ledger, notes.replace("Older release", "Other release"), "CHANGELOG.md"),
        ):
            with self.subTest(change=label):
                (self.root / "Version.md").write_text(rows, encoding="utf-8")
                (self.root / "CHANGELOG.md").write_text(details, encoding="utf-8")
                snapshot = self.check()
                self.assertEqual(snapshot.returncode, 0, snapshot.stderr)
                result = self.check("--base", base)
                if error:
                    self.assertNotEqual(result.returncode, 0, result.stdout)
                    self.assertIn(error, result.stderr)
                else:
                    self.assertEqual(result.returncode, 0, result.stderr)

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

    def test_footer_link_cannot_mask_broken_navigation(self):
        for name in ("README.md", "README.zh-Hans.md"):
            with self.subTest(file=name):
                path = self.root / name
                broken = self.files[name].replace("CHANGELOG.md", "https://example.org/CHANGELOG.md")
                path.write_text(broken + "\n\n[More](CHANGELOG.md)\n", encoding="utf-8")
                result = self.check()
                path.write_text(self.files[name], encoding="utf-8")
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn(name, result.stderr)

    def test_reject_drift(self):
        for name, old, new in (
            ("project.yml", '"6"', '"7"'),
            ("site/package.json", "0.1.1", "0.1.2"),
            ("BrowserExtension/WebExtension/package.json", "0.1.1", "0.1.2"),
            ("README.md", 'href="Version.md"', 'href="https://example.org/Version.md"'),
            ("README.zh-Hans.md", "(CHANGELOG.md)", "(/CHANGELOG.md)"),
            ("Version.md", "---:", "broken"),
            ("Version.md", "| 0.1.1 |", "\n| 0.1.1 |"),
            ("Version.md", "| 0.1.0 |", "note\n| 0.1.0 |"),
            ("Version.md", "2026-12-24", "20261224"),
            ("Version.md", "| 修复 |", "| TBD |"),
            ("Version.md", "| 修复 |", "|  |"),
            ("Version.md", "0.1.0 | 5", "0.1.0 | 6"),
            ("CHANGELOG.md", "2026-12-24", "2026-12-23"),
            ("CHANGELOG.md", "- 修复问题", ""),
            ("CHANGELOG.md", "- 修复问题", " --- \n- 修复问题"),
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
