#!/usr/bin/env python3
"""
Checks domain RDAP (.com/.app/.dev/.io), GitHub user/org & repos, pub.dev, npm,
and Apple App Store (iTunes Search API) for Lumestead rename candidates.
"""

from __future__ import annotations

import json
import subprocess
import time
import urllib.parse
from pathlib import Path

CANDIDATES = [
    "Aperline",
    "Kepsora",
    "Stillhaven",
    "Rollhaven",
    "Framestead",
    "Lumestead",
    "Photostead",
    "Heliora",
    "Emulsa",
    "Contactry",
    # Added candidates
    "Baryta",
    "Proofwell",
    "Lenswell",
    "Frameark",
    "Keepshelf",
]

TLDS = ["com", "app", "dev", "io"]
USER_AGENT = "NameCheckAudit/1.0"


def http_get(url: str) -> tuple[int, str]:
    res = subprocess.run(
        [
            "curl.exe",
            "-sL",
            "--max-time",
            "12",
            "-A",
            USER_AGENT,
            "-w",
            "\n__CODE__:%{http_code}",
            url,
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    out = res.stdout
    if "\n__CODE__:" not in out:
        return 0, ""
    body, code_str = out.rsplit("\n__CODE__:", 1)
    try:
        code = int(code_str.strip())
    except ValueError:
        code = 0
    return code, body


def rdap_status(domain: str) -> str:
    code, _ = http_get(f"https://rdap.org/domain/{domain}")
    if code == 404:
        return "404(avail?)"
    if code == 200:
        return "200(taken)"
    return f"{code}(err)"


def check_github(name: str) -> tuple[str, int, list[str]]:
    lower = name.lower()
    user_code, _ = http_get(f"https://github.com/{lower}")
    user_state = "taken" if user_code == 200 else ("free" if user_code == 404 else f"http:{user_code}")

    q = urllib.parse.quote(f"{lower} in:name")
    repo_code, repo_body = http_get(
        f"https://api.github.com/search/repositories?q={q}&per_page=10"
    )
    exact_hits: list[str] = []
    total_count = -1
    if repo_code == 200:
        try:
            data = json.loads(repo_body)
            total_count = int(data.get("total_count", 0))
            for item in data.get("items", []):
                rname = str(item.get("name", "")).lower()
                if rname == lower:
                    exact_hits.append(item.get("full_name", rname))
        except json.JSONDecodeError:
            pass
    return user_state, total_count, exact_hits


def check_pub(name: str) -> str:
    code, _ = http_get(f"https://pub.dev/api/packages/{name.lower()}")
    if code == 404:
        return "free"
    if code == 200:
        return "taken"
    return f"http:{code}"


def check_npm(name: str) -> str:
    code, _ = http_get(f"https://registry.npmjs.org/{name.lower()}")
    if code == 404:
        return "free"
    if code == 200:
        return "taken"
    return f"http:{code}"


def edit_distance(a: str, b: str) -> int:
    a, b = a.lower(), b.lower()
    dp = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        prev = dp[0]
        dp[0] = i
        for j, cb in enumerate(b, 1):
            cur = dp[j]
            dp[j] = prev if ca == cb else 1 + min(prev, dp[j], dp[j - 1])
            prev = cur
    return dp[-1]


def check_itunes(name: str) -> list[str]:
    q = urllib.parse.quote(name)
    code, body = http_get(
        f"https://itunes.apple.com/search?term={q}&entity=software&limit=15"
    )
    if code != 200:
        return [f"http:{code}"]
    hits: list[str] = []
    try:
        results = json.loads(body).get("results", [])
        target = name.lower()
        for app in results:
            track = str(app.get("trackName", ""))
            first_word = track.split(":")[0].split("-")[0].strip().lower()
            dist = edit_distance(target, first_word)
            if target in track.lower() or dist <= 1:
                genre = app.get("primaryGenreName", "")
                hits.append(f"{track} [{genre}]")
    except json.JSONDecodeError:
        pass
    return hits


def main() -> int:
    out_records = []
    for name in CANDIDATES:
        lower = name.lower()
        domains = {tld: rdap_status(f"{lower}.{tld}") for tld in TLDS}
        gh_user, gh_total, gh_exact = check_github(name)
        pub = check_pub(name)
        npm = check_npm(name)
        itunes = check_itunes(name)
        rec = {
            "name": name,
            "domains": domains,
            "github_user": gh_user,
            "github_search_total": gh_total,
            "github_exact_repos": gh_exact,
            "pub_dev": pub,
            "npm": npm,
            "itunes_hits": itunes,
        }
        out_records.append(rec)
        print(
            f"{name:12s} | com={domains['com']:11s} app={domains['app']:11s} "
            f"dev={domains['dev']:11s} io={domains['io']:11s} | "
            f"gh_u={gh_user:6s} gh_exact={len(gh_exact)} | "
            f"pub={pub:5s} npm={npm:5s} | itunes={len(itunes)} {itunes[:2]}"
        )
        time.sleep(0.35)

    out_path = Path(__file__).resolve().parent.parent / "docs" / "legal" / "name_check_raw.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(out_records, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
