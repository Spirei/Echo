#!/usr/bin/env python3
"""Check Echo's version ledger, detailed notes and build metadata on both hosts."""

import json
import re
import subprocess
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SEMVER = r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}"


def check_history(ledger: str, changelog: str, version: str, build: int) -> int:
    # Only the section before the next H1 belongs to Echo. Upstream versions can overlap ours.
    echo = changelog.split("\n# ", 1)[0]
    sections = re.split(r"^## (.+)$", echo, flags=re.MULTILINE)[1:]
    rows = [line for line in ledger.splitlines() if line.startswith("|")]
    if len(rows) < 3 or len(rows) - 2 != len(sections) // 2:
        raise ValueError("Version.md and CHANGELOG.md must list the same Echo versions")
    previous = None
    for index, line in enumerate(rows[2:]):
        fields = [value.strip() for value in line.split("|")]
        if len(fields) != 6 or fields[-1] or not fields[4]:
            raise ValueError(f"Expected version, Build, date and summary in Version.md: {line}")
        _, number, counter, day, _, _ = fields
        if not re.fullmatch(SEMVER, number) or not re.fullmatch("[1-9][0-9]*", counter):
            raise ValueError(f"Invalid version or Build in Version.md: {line}")
        if index == 0 and (number, int(counter)) != (version, build):
            raise ValueError(f"Version.md must start with Echo {version} Build {build}")
        current = (tuple(map(int, number.split("."))), int(counter), date.fromisoformat(day))
        if previous and (current[0] >= previous[0] or current[1] >= previous[1] or current[2] > previous[2]):
            raise ValueError(f"Version.md must be newest first with increasing versions and Builds: {line}")
        heading, notes = sections[index * 2:index * 2 + 2]
        if heading != f"{number} — {day}" or not re.search(r"^[-*] +\S", notes, re.MULTILINE):
            raise ValueError(f"Missing or unmatched CHANGELOG.md notes for {number} — {day}")
        previous = current
    if (number, counter) != ("0.1.0", "5"):
        raise ValueError("Keep the Echo 0.1.0 Build 5 baseline in Version.md")
    return len(rows) - 2


def main() -> None:
    def declared(key: str) -> str:
        # WebDAV checkouts may be readable but mounted noexec.
        return subprocess.check_output(["bash", ROOT / "scripts/echo-version.sh", key], text=True).strip()

    version, build = declared("version"), int(declared("build"))
    for name in ("site/package.json", "BrowserExtension/WebExtension/package.json"):
        if json.loads((ROOT / name).read_text(encoding="utf-8")).get("version") != version:
            raise ValueError(f"{name} must declare Echo {version}")
    count = check_history((ROOT / "Version.md").read_text(encoding="utf-8"),
                          (ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), version, build)
    print(f"PASS Echo {version} Build {build}, {count} version records, changelog and both packages")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error))
