#!/usr/bin/env python3
"""Spot-checks every entry in tools/seed_assets/LICENSES.md against its Wikimedia Commons source page and API metadata."""

import json
import subprocess
import time
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIC_PATH = ROOT / "tools" / "seed_assets" / "LICENSES.md"

ALLOWED = ("cc0", "cc-zero", "public domain", "pd-self", "pd-usgov", "pd-old", "pd-author")


def fetch_api_licenses(file_titles: list[str]) -> dict[str, str]:
    licenses: dict[str, str] = {}
    for i in range(0, len(file_titles), 20):
        chunk = file_titles[i : i + 20]
        params = urllib.parse.urlencode(
            {
                "action": "query",
                "titles": "|".join(chunk),
                "prop": "imageinfo",
                "iiprop": "extmetadata",
                "format": "json",
            }
        )
        api_url = f"https://commons.wikimedia.org/w/api.php?{params}"
        res = subprocess.run(
            ["curl.exe", "-fsSL", "--retry", "2", "-A", "LumesteadAudit/1.0", api_url],
            capture_output=True,
            text=True,
            check=True,
        )
        data = json.loads(res.stdout)
        # Map normalized titles back
        norm_map = {
            item["to"]: item["from"]
            for item in data.get("query", {}).get("normalized", [])
        }
        for pg in data.get("query", {}).get("pages", {}).values():
            title = pg.get("title", "")
            orig_title = norm_map.get(title, title)
            infos = pg.get("imageinfo") or []
            if infos:
                lic = str(
                    infos[0]
                    .get("extmetadata", {})
                    .get("LicenseShortName", {})
                    .get("value", "")
                ).strip()
                licenses[orig_title] = lic
                licenses[title] = lic
        time.sleep(0.25)
    return licenses


def main() -> int:
    lines = LIC_PATH.read_text(encoding="utf-8").splitlines()
    rows = [l for l in lines if l.startswith("| `lumestead_")]
    entries = []
    for row in rows:
        cols = [c.strip() for c in row.strip("|").split("|")]
        fname, title, dims, claimed_lic, author, url = cols[:6]
        file_title = urllib.parse.unquote(url.split("/wiki/")[-1])
        entries.append((fname.strip("`"), claimed_lic, url, file_title))

    api_licenses = fetch_api_licenses([e[3] for e in entries])

    failures = []
    for fname, claimed_lic, url, file_title in entries:
        r = subprocess.run(
            ["curl.exe", "-sIL", "--retry", "2", "-o", "NUL", "-w", "%{http_code}", "-A", "LumesteadAudit/1.0", url],
            capture_output=True,
            text=True,
        )
        http_code = r.stdout.strip()
        live_lic = api_licenses.get(file_title) or api_licenses.get(file_title.replace("_", " ")) or ""
        ok_http = http_code == "200"
        ok_lic = bool(live_lic) and any(k in live_lic.lower() for k in ALLOWED)
        if not (ok_http and ok_lic):
            failures.append((fname, http_code, claimed_lic, live_lic, url))
            print(f"FAIL {fname}: HTTP={http_code}, claimed={claimed_lic!r}, live={live_lic!r}")
        else:
            print(f"OK   {fname}: HTTP 200, live={live_lic}")
        time.sleep(0.1)

    print(f"\nSummary: {len(entries) - len(failures)}/{len(entries)} verified, {len(failures)} failed.")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
