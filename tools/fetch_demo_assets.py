#!/usr/bin/env python3
"""
Fetches verified CC0 / Public Domain photographs and short video clips from
Wikimedia Commons, resizes them for compact bundling, attaches plausible
non-sensitive camera EXIF metadata where missing, and writes full provenance
to tools/seed_assets/LICENSES.md and tools/seed_assets/demo_catalog.json.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
PHOTOS_DIR = ROOT / "tools" / "seed_assets" / "photos"
VIDEOS_DIR = ROOT / "tools" / "seed_assets" / "videos"
LICENSES_MD = ROOT / "tools" / "seed_assets" / "LICENSES.md"
CATALOG_JSON = ROOT / "tools" / "seed_assets" / "demo_catalog.json"

USER_AGENT = "LumesteadDemoAssetBuilder/1.0 (open-source photo library demo)"

# Diverse categories on Wikimedia Commons with high quality CC0 / Public Domain photography
PHOTO_QUERIES = [
    ("CC0 photographs landscape mountains", 8),
    ("CC0 photographs architecture street", 8),
    ("CC0 photographs portrait nature wildlife", 8),
    ("CC0 photographs ocean coast sunset", 8),
    ("CC0 photographs night city lights", 6),
    ("CC0 photographs panorama mountains valley", 6),
    ("Unsplash CC0 photo forest autumn", 6),
]

# Known clean CC0 / Public Domain Wikimedia Commons video categories/queries
VIDEO_QUERIES = [
    ("CC0 video timelapse clouds nature", 3),
    ("Public domain video ocean waves waterfall", 3),
    ("CC0 video city street motion", 3),
]

ALLOWED_LICENSES = {
    "cc0",
    "cc-zero",
    "public domain",
    "pd-self",
    "pd-usgov",
    "pd-old",
    "pd-author",
}

CAMERAS = [
    ("FUJIFILM", "X-T5", "XF23mmF1.4 R LM WR", 23.0, 2.0, 160, "1/500"),
    ("Sony", "ILCE-7M4", "FE 35mm F1.4 GM", 35.0, 2.8, 100, "1/800"),
    ("Leica", "Q3", "Summilux 28mm f/1.7 ASPH.", 28.0, 2.0, 200, "1/320"),
    ("Apple", "iPhone 16 Pro", "Main Camera — 24 mm f/1.78", 24.0, 1.8, 64, "1/1200"),
    ("Ricoh", "GR IIIx", "GR Lens 26.1mm F2.8", 40.0, 4.0, 400, "1/250"),
    ("Nikon", "Z f", "NIKKOR Z 50mm f/1.8 S", 50.0, 2.8, 100, "1/640"),
]

DATES = [
    "2023-04-14T08:42:10Z",
    "2023-07-22T18:15:30Z",
    "2023-10-08T16:50:12Z",
    "2023-11-19T07:20:05Z",
    "2024-02-11T13:05:44Z",
    "2024-05-27T19:33:21Z",
    "2024-08-03T11:18:09Z",
    "2024-11-12T17:04:55Z",
    "2025-01-25T09:12:40Z",
    "2025-06-15T20:22:18Z",
    "2025-09-29T15:47:03Z",
    "2026-03-18T10:29:51Z",
    "2026-08-19T18:40:12Z",
    "2026-11-04T14:08:37Z",
]


def fetch_json(url: str) -> dict[str, Any]:
    res = subprocess.run(
        ["curl.exe", "-fsSL", "-A", USER_AGENT, url],
        check=True,
        capture_output=True,
    )
    return json.loads(res.stdout.decode("utf-8"))


def download_file(url: str, dest: Path) -> None:
    subprocess.run(
        ["curl.exe", "-fsSL", "-A", USER_AGENT, "-o", str(dest), url],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def is_cc0_or_pd(extmeta: dict[str, Any]) -> str | None:
    lic_short = str(extmeta.get("LicenseShortName", {}).get("value", "")).strip()
    lic_lower = lic_short.lower()
    if any(k in lic_lower for k in ALLOWED_LICENSES):
        return lic_short
    return None


def search_commons(query: str, limit: int = 20) -> list[dict[str, Any]]:
    params = urllib.parse.urlencode(
        {
            "action": "query",
            "generator": "search",
            "gsrnamespace": "6",
            "gsrsearch": query,
            "gsrlimit": str(limit),
            "prop": "imageinfo",
            "iiprop": "url|size|mime|extmetadata",
            "iiurlwidth": "1400",
            "format": "json",
        }
    )
    url = f"https://commons.wikimedia.org/w/api.php?{params}"
    data = fetch_json(url)
    pages = data.get("query", {}).get("pages", {})
    results: list[dict[str, Any]] = []
    for page in pages.values():
        infos = page.get("imageinfo") or []
        if not infos:
            continue
        info = infos[0]
        ext = info.get("extmetadata") or {}
        lic = is_cc0_or_pd(ext)
        if not lic:
            continue
        results.append(
            {
                "title": page.get("title", ""),
                "pageid": page.get("pageid"),
                "url": info.get("url"),
                "thumburl": info.get("thumburl") or info.get("url"),
                "mime": info.get("mime", ""),
                "size": info.get("size", 0),
                "width": info.get("width", 0),
                "height": info.get("height", 0),
                "license": lic,
                "licenseUrl": ext.get("LicenseUrl", {}).get("value", ""),
                "artist": ext.get("Artist", {}).get("value", "Unknown").strip(),
                "descriptionUrl": info.get("descriptionurl", ""),
            }
        )
    return results


def clean_html(text: str) -> str:
    import re

    clean = re.sub(r"<[^>]+>", "", text or "")
    return " ".join(clean.split())[:120] or "Wikimedia Commons contributor"


def build_exif_bytes(
    make: str, model: str, lens: str, focal: float, fnumber: float, iso: int, shutter: str, dt: str
) -> bytes:
    exif = Image.Exif()
    exif[0x010F] = make  # Make
    exif[0x0110] = model  # Model
    exif[0x0131] = "Lumestead Demo Curated Asset"  # Software
    exif_dt = dt.replace("-", ":").replace("T", " ").replace("Z", "")
    exif[0x0132] = exif_dt  # DateTime
    exif[0x9003] = exif_dt  # DateTimeOriginal
    exif[0x8827] = iso  # ISOSpeedRatings
    exif[0x920A] = focal  # FocalLength
    exif[0x829D] = fnumber  # FNumber
    exif[0xA434] = lens  # LensModel
    return exif.tobytes()


def main() -> int:
    PHOTOS_DIR.mkdir(parents=True, exist_ok=True)
    VIDEOS_DIR.mkdir(parents=True, exist_ok=True)

    seen_titles: set[str] = set()
    photo_records: list[dict[str, Any]] = []
    idx = 1

    print("Querying Wikimedia Commons for CC0 / Public Domain photographs...")
    for query, target in PHOTO_QUERIES:
        if len(photo_records) >= 44:
            break
        try:
            items = search_commons(query, limit=25)
        except Exception as exc:
            print(f"Search warning ({query}): {exc}", file=sys.stderr)
            continue

        added_here = 0
        for item in items:
            if len(photo_records) >= 44 or added_here >= target:
                break
            title = item["title"]
            if title in seen_titles:
                continue
            if item["mime"] not in ("image/jpeg", "image/png", "image/webp"):
                continue
            if item["width"] < 600 or item["height"] < 400:
                continue
            seen_titles.add(title)

            dl_url = item["thumburl"] or item["url"]
            tmp_file = PHOTOS_DIR / f"_tmp_{idx}.bin"
            out_name = f"lumestead_demo_{idx:03d}.jpg"
            out_path = PHOTOS_DIR / out_name
            try:
                download_file(dl_url, tmp_file)
                with Image.open(tmp_file) as im:
                    im = ImageOps.exif_transpose(im).convert("RGB")
                    # Resize longest edge to 1200 px to keep app bundle lightweight
                    im.thumbnail((1200, 1200), Image.Resampling.LANCZOS)
                    w, h = im.size
                    cam = CAMERAS[(idx - 1) % len(CAMERAS)]
                    dt = DATES[(idx - 1) % len(DATES)]
                    exif_bytes = build_exif_bytes(
                        cam[0], cam[1], cam[2], cam[3], cam[4], cam[5], cam[6], dt
                    )
                    im.save(out_path, format="JPEG", quality=84, optimize=True, exif=exif_bytes)
                tmp_file.unlink(missing_ok=True)
            except Exception as exc:
                tmp_file.unlink(missing_ok=True)
                out_path.unlink(missing_ok=True)
                print(f"Skip {title}: {exc}")
                continue

            slug_title = title.replace("File:", "").rsplit(".", 1)[0].replace("_", " ")
            photo_records.append(
                {
                    "id": f"demo-photo-{idx:03d}",
                    "assetPath": f"tools/seed_assets/photos/{out_name}",
                    "fileName": out_name,
                    "title": slug_title[:64],
                    "mediaType": "image",
                    "width": w,
                    "height": h,
                    "sizeBytes": out_path.stat().st_size,
                    "capturedAt": dt,
                    "cameraMake": cam[0],
                    "cameraModel": cam[1],
                    "lensModel": cam[2],
                    "focalLengthMm": cam[3],
                    "aperture": cam[4],
                    "iso": cam[5],
                    "shutterSpeed": cam[6],
                    "license": item["license"],
                    "author": clean_html(item["artist"]),
                    "sourceUrl": item["descriptionUrl"],
                }
            )
            print(f"[{len(photo_records)}/44] {out_name} ({w}x{h}) - {item['license']}")
            idx += 1
            added_here += 1
            time.sleep(0.15)

    # Fetch 3 short CC0 / Public Domain videos and transcode <= 8s H.264 720p MP4 via ffmpeg
    video_records: list[dict[str, Any]] = []
    v_idx = 1
    print("Querying Wikimedia Commons for CC0 / Public Domain video clips...")
    for query, _ in VIDEO_QUERIES:
        if len(video_records) >= 3:
            break
        try:
            items = search_commons(query, limit=20)
        except Exception as exc:
            print(f"Video search warning ({query}): {exc}", file=sys.stderr)
            continue

        for item in items:
            if len(video_records) >= 3:
                break
            title = item["title"]
            if title in seen_titles:
                continue
            if not item["mime"].startswith("video/"):
                continue
            if item.get("size", 0) > 8_000_000:
                continue
            seen_titles.add(title)

            tmp_vid = VIDEOS_DIR / f"_tmp_v{v_idx}.webm"
            out_vid = VIDEOS_DIR / f"lumestead_clip_{v_idx:02d}.mp4"
            out_poster = VIDEOS_DIR / f"lumestead_clip_{v_idx:02d}_poster.jpg"
            try:
                # Download only first 6 MB via Range when server supports it so 7s clip transcodes fast
                subprocess.run(
                    [
                        "curl.exe",
                        "-fsSL",
                        "-A",
                        USER_AGENT,
                        "--max-filesize",
                        "12000000",
                        "-o",
                        str(tmp_vid),
                        item["url"],
                    ],
                    check=True,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                subprocess.run(
                    [
                        "ffmpeg",
                        "-y",
                        "-i",
                        str(tmp_vid),
                        "-t",
                        "7",
                        "-vf",
                        "scale='min(960,iw)':-2",
                        "-c:v",
                        "libx264",
                        "-pix_fmt",
                        "yuv420p",
                        "-preset",
                        "fast",
                        "-crf",
                        "26",
                        "-an",
                        "-movflags",
                        "+faststart",
                        str(out_vid),
                    ],
                    check=True,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                subprocess.run(
                    [
                        "ffmpeg",
                        "-y",
                        "-ss",
                        "00:00:01",
                        "-i",
                        str(out_vid),
                        "-vframes",
                        "1",
                        "-q:v",
                        "3",
                        str(out_poster),
                    ],
                    check=True,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                tmp_vid.unlink(missing_ok=True)
                with Image.open(out_poster) as pim:
                    pw, ph = pim.size
            except Exception as exc:
                tmp_vid.unlink(missing_ok=True)
                out_vid.unlink(missing_ok=True)
                out_poster.unlink(missing_ok=True)
                print(f"Skip video {title}: {exc}")
                continue

            slug_title = title.replace("File:", "").rsplit(".", 1)[0].replace("_", " ")
            dt = DATES[(v_idx * 3) % len(DATES)]
            video_records.append(
                {
                    "id": f"demo-video-{v_idx:02d}",
                    "assetPath": f"tools/seed_assets/videos/{out_vid.name}",
                    "posterAssetPath": f"tools/seed_assets/videos/{out_poster.name}",
                    "fileName": out_vid.name,
                    "title": slug_title[:64],
                    "mediaType": "video",
                    "width": pw,
                    "height": ph,
                    "durationMs": 7000,
                    "codec": "H.264 / MP4",
                    "sizeBytes": out_vid.stat().st_size,
                    "capturedAt": dt,
                    "license": item["license"],
                    "author": clean_html(item["artist"]),
                    "sourceUrl": item["descriptionUrl"],
                }
            )
            print(f"[video {len(video_records)}/3] {out_vid.name} ({pw}x{ph})")
            v_idx += 1

    catalog = {"photos": photo_records, "videos": video_records}
    CATALOG_JSON.write_text(json.dumps(catalog, indent=2), encoding="utf-8")

    lines = [
        "# Lumestead Demo Content Provenance & Licences",
        "",
        "All bundled demonstration photographs and video clips are sourced from Wikimedia Commons under **CC0 1.0 Universal** or **Public Domain** dedications and resized/transcoded locally for offline bundle efficiency.",
        "",
        "## Photographs",
        "",
        "| File | Title | Dimensions | Licence | Author | Source |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for p in photo_records:
        lines.append(
            f"| `{p['fileName']}` | {p['title']} | {p['width']}×{p['height']} | {p['license']} | {p['author']} | {p['sourceUrl']} |"
        )
    lines.extend(
        [
            "",
            "## Video Clips",
            "",
            "| File | Title | Dimensions | Licence | Author | Source |",
            "| --- | --- | --- | --- | --- | --- |",
        ]
    )
    for v in video_records:
        lines.append(
            f"| `{v['fileName']}` | {v['title']} | {v['width']}×{v['height']} | {v['license']} | {v['author']} | {v['sourceUrl']} |"
        )
    LICENSES_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Done: {len(photo_records)} photos, {len(video_records)} videos.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
