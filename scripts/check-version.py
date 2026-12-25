#!/usr/bin/env python3
"""Check Echo's version ledger, detailed notes and build metadata on both hosts."""

import argparse
import json
import re
import subprocess
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SEMVER = r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}"


def ledger_rows(ledger: str) -> list:
    # Blank lines or prose between rows break the rendered table on both hosts.
    lines = ledger.splitlines()
    indices = [i for i, line in enumerate(lines) if line.startswith("|")]
    rows = lines[indices[0]:indices[-1] + 1] if indices else []
    if (len(rows) < 3 or len(rows[0].split("|")) != 6
            or not re.fullmatch(r"\|(?:\s*:?-{3,}:?\s*\|){4}", rows[1])):
        raise ValueError("Version.md must have a four-column Markdown table")
    records = []
    for line in rows[2:]:
        fields = [value.strip() for value in line.split("|")]
        if len(fields) != 6 or fields[-1] or not re.search(r"[\u3400-\u9fff]", fields[4]):
            raise ValueError(f"Expected version, Build, date and Chinese summary in Version.md: {line}")
        _, number, counter, day, _, _ = fields
        if not re.fullmatch(SEMVER, number) or not re.fullmatch("[1-9][0-9]*", counter):
            raise ValueError(f"Invalid version or Build in Version.md: {line}")
        if not re.fullmatch("[0-9]{4}-[0-9]{2}-[0-9]{2}", day):
            raise ValueError(f"Expected YYYY-MM-DD in Version.md: {line}")
        records.append((number, int(counter), day))
    return records


def check_base(base: str, records: list, upstream: str) -> None:
    if len(base) not in (40, 64) or not re.fullmatch(r"[0-9a-fA-F]+", base):
        raise ValueError("--base requires a full commit SHA")

    def git(*args: str) -> str:
        return subprocess.check_output(["git", *args], cwd=ROOT, encoding="utf-8")

    # The first ledger can be added on a branch that predates Version.md. An unreadable
    # commit is an error, not evidence that there were no previous records.
    paths = git("ls-tree", "--name-only", f"{base}^{{commit}}", "--", "Version.md", "CHANGELOG.md").splitlines()
    if "Version.md" in paths:
        old = ledger_rows(git("show", f"{base}:Version.md"))
        if not old or records[-len(old):] != old:
            raise ValueError("Version.md must prepend new records and preserve existing versions, Builds and dates")
    if "CHANGELOG.md" in paths:
        old_upstream = git("show", f"{base}:CHANGELOG.md").partition("\n# ")[2]
        if old_upstream and upstream.strip() != old_upstream.strip():
            raise ValueError("CHANGELOG.md must preserve upstream history")


def check_history(ledger: str, changelog: str, version: str, build: int, base=None) -> int:
    # Only the section before the next H1 belongs to Echo. Upstream versions can overlap ours.
    echo, _, upstream = changelog.partition("\n# ")
    sections = re.split(r"^## (.+)$", echo, flags=re.MULTILINE)[1:]
    records = ledger_rows(ledger)
    if not records or len(records) != len(sections) // 2:
        raise ValueError("Version.md and CHANGELOG.md must list the same Echo versions")
    previous = None
    for index, (number, counter, day) in enumerate(records):
        if index == 0 and (number, counter) != (version, build):
            raise ValueError(f"Version.md must start with Echo {version} Build {build}")
        current = (tuple(map(int, number.split("."))), counter, date.fromisoformat(day))
        if previous and (current[0] >= previous[0] or current[1] >= previous[1] or current[2] > previous[2]):
            raise ValueError(f"Version.md must be newest first with increasing versions and Builds: {number}")
        heading, notes = sections[index * 2:index * 2 + 2]
        # The release notes extractor stops at a standalone Markdown rule.
        notes = re.split(r"^[ \t]*---[ \t]*$", notes, maxsplit=1, flags=re.MULTILINE)[0]
        if heading != f"{number} — {day}" or not re.search(r"^[-*] +\S", notes, re.MULTILINE):
            raise ValueError(f"Missing or unmatched CHANGELOG.md notes for {number} — {day}")
        previous = current
    if (number, counter) != ("0.1.0", 5):
        raise ValueError("Keep the Echo 0.1.0 Build 5 baseline in Version.md")
    if base is not None:
        check_base(base, records, upstream)
    return len(records)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", metavar="SHA", help="Preserve version records and upstream history from this commit")
    args = parser.parse_args()

    def declared(key: str) -> str:
        # WebDAV checkouts may be readable but mounted noexec.
        return subprocess.check_output(["bash", ROOT / "scripts/echo-version.sh", key], text=True).strip()

    version, build = declared("version"), int(declared("build"))
    for name in ("site/package.json", "BrowserExtension/WebExtension/package.json"):
        if json.loads((ROOT / name).read_text(encoding="utf-8")).get("version") != version:
            raise ValueError(f"{name} must declare Echo {version}")
    for name in ("README.md", "README.zh-Hans.md"):
        content = (ROOT / name).read_text(encoding="utf-8")
        # The two navigation links belong together. A second changelog link farther
        # down the README must not hide a broken or host-specific link in the header.
        links = [rf"""(?:href=["'](?:\./)?{re.escape(target)}["']|\]\((?:\./)?{re.escape(target)}\))"""
                 for target in ("Version.md", "CHANGELOG.md")]
        if not any(all(re.search(link, block) for link in links) for block in re.split(r"\n\s*\n", content)):
            raise ValueError(f"{name} must link to Version.md and CHANGELOG.md together using relative paths")
    count = check_history((ROOT / "Version.md").read_text(encoding="utf-8"),
                          (ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), version, build, args.base)
    print(f"PASS Echo {version} Build {build}, {count} version records, changelog and both packages")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error))
