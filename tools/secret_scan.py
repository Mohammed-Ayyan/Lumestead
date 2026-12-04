#!/usr/bin/env python3
"""
Scans working tree and full git commit history for GitHub tokens and PEM private keys.
Fails with exit code 1 if any match is found outside the explicit synthetic unit-test fixtures.
"""

from __future__ import annotations

import argparse
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

SECRET_PATTERNS = [
    ("GitHub Token", re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9_]{12,}\b")),
    ("GitHub Fine-Grained PAT", re.compile(r"\bgithub_pat_[A-Za-z0-9_]{16,}\b")),
    ("PEM Private Key Header", re.compile(r"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----")),
]

# Explicit dummy unit-test tokens used exclusively inside redactor/proxy tests (never real secrets)
ALLOWED_TEST_FIXTURES = {
    "ghu_1234567890abcdef1234",
    "ghr_abcdef1234567890abcd",
    "github_pat_11ABCDEFG_0123456789abcdef",
    "ghu_test_token_12345678",
    "ghu_test_token_123456",
    "ghu_rotated_token_123456",
    "ghr_rotated_refresh_123456",
    "ghu_expiring_soon_123456",
    "ghr_initial_refresh_123456",
}

SKIP_DIRS = {".git", ".dart_tool", "build", "node_modules"}


def scan_text(label: str, text: str, findings: list[str]) -> None:
    for idx, line in enumerate(text.splitlines(), 1):
        for kind, pat in SECRET_PATTERNS:
            for match in pat.finditer(line):
                val = match.group(0)
                if val in ALLOWED_TEST_FIXTURES:
                    continue
                prefix = val[:10] + "..." if len(val) > 12 else val
                findings.append(f"{label}:{idx}: [{kind}] {prefix}")


def scan_working_tree(findings: list[str]) -> int:
    count = 0
    for p in sorted(ROOT.rglob("*")):
        if any(s in p.parts for s in SKIP_DIRS) or not p.is_file():
            continue
        # Never scan ignored local env or PEM files themselves, only verify git wouldn't track them;
        # Wait: scan tracked files + non-ignored untracked files via git ls-files!
        count += 1
    res = subprocess.run(
        ["git", "ls-files", "-co", "--exclude-standard"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=True,
    )
    scanned = 0
    for rel in res.stdout.splitlines():
        p = ROOT / rel
        if not p.is_file():
            continue
        if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".mp4", ".ttf", ".otf", ".wasm", ".ico", ".icns", ".heic"}:
            continue
        try:
            txt = p.read_text(encoding="utf-8")
        except Exception:
            continue
        scanned += 1
        scan_text(rel, txt, findings)
    return scanned


def scan_git_history(findings: list[str]) -> int:
    rev = subprocess.run(
        ["git", "rev-list", "--all"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    commits = [c.strip() for c in rev.stdout.splitlines() if c.strip()]
    proc = subprocess.run(
        ["git", "log", "--all", "-p", "--no-color", "--unified=0"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=True,
    )
    cur_commit = "unknown"
    cur_file = "unknown"
    for line in proc.stdout.splitlines():
        if line.startswith("commit "):
            cur_commit = line.split()[1][:10]
        elif line.startswith("+++ b/"):
            cur_file = line[6:]
        elif line.startswith("+") and not line.startswith("+++"):
            content = line[1:]
            for kind, pat in SECRET_PATTERNS:
                for match in pat.finditer(content):
                    val = match.group(0)
                    if val in ALLOWED_TEST_FIXTURES:
                        continue
                    prefix = val[:10] + "..." if len(val) > 12 else val
                    findings.append(f"git:{cur_commit} ({cur_file}): [{kind}] {prefix}")
    return len(commits)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--history", action="store_true", help="Scan full git commit history too")
    args = parser.parse_args()

    findings: list[str] = []
    files_scanned = scan_working_tree(findings)
    commits_scanned = 0
    if args.history:
        commits_scanned = scan_git_history(findings)

    if findings:
        sys.stderr.write("SECRET SCAN FAILED:\n")
        for f in findings:
            sys.stderr.write(f"  {f}\n")
        return 1

    print(
        f"Secret scan clean: {files_scanned} non-ignored files"
        + (f", {commits_scanned} commits" if args.history else "")
        + "."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
