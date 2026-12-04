#!/usr/bin/env python3
import json
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
VID_DIR = ROOT / "tools" / "seed_assets" / "videos"
VID_DIR.mkdir(parents=True, exist_ok=True)
CAT_PATH = ROOT / "tools" / "seed_assets" / "demo_catalog.json"
LIC_PATH = ROOT / "tools" / "seed_assets" / "LICENSES.md"

SOURCES = [
    (
        "Clouds Stream Off Islands in the Aegean Sea",
        "https://upload.wikimedia.org/wikipedia/commons/1/17/Clouds_Stream_Off_of_Islands_in_the_Aegean_Sea_%28CIRA_2024-01-10_-_labels%29.webm",
        "https://commons.wikimedia.org/wiki/File:Clouds_Stream_Off_of_Islands_in_the_Aegean_Sea_(CIRA_2024-01-10_-_labels).webm",
        "NOAA / CIRA",
        "2024-01-10T12:00:00Z",
    ),
    (
        "Clouds Swirl Above the Ross Sea",
        "https://upload.wikimedia.org/wikipedia/commons/7/7e/Clouds_Swirl_Above_the_Ross_Sea_%28CIRA_2023-12-19_-_nolabels%29.webm",
        "https://commons.wikimedia.org/wiki/File:Clouds_Swirl_Above_the_Ross_Sea_(CIRA_2023-12-19_-_nolabels).webm",
        "NOAA / CIRA",
        "2023-12-19T12:00:00Z",
    ),
    (
        "Cloud Streets Flowing in Labrador Sea",
        "https://upload.wikimedia.org/wikipedia/commons/5/59/Clouds_streets_flowing_in_Labrador_Sea_%28CIRA_2020-03-02%29.webm",
        "https://commons.wikimedia.org/wiki/File:Clouds_streets_flowing_in_Labrador_Sea_(CIRA_2020-03-02).webm",
        "NOAA / CIRA",
        "2020-03-02T12:00:00Z",
    ),
]


def main() -> int:
    catalog = json.loads(CAT_PATH.read_text(encoding="utf-8"))
    videos = []
    for i, (title, url, src_url, author, dt) in enumerate(SOURCES, 1):
        tmp = VID_DIR / f"_tmp_{i}.webm"
        mp4 = VID_DIR / f"lumestead_clip_{i:02d}.mp4"
        poster = VID_DIR / f"lumestead_clip_{i:02d}_poster.jpg"
        subprocess.run(
            ["curl.exe", "-fsSL", "-A", "LumesteadDemo/1.0", "-o", str(tmp), url],
            check=True,
        )
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-i",
                str(tmp),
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
                str(mp4),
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
                str(mp4),
                "-vframes",
                "1",
                "-q:v",
                "3",
                str(poster),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        tmp.unlink(missing_ok=True)
        with Image.open(poster) as im:
            pw, ph = im.size
        videos.append(
            {
                "id": f"demo-video-{i:02d}",
                "assetPath": f"tools/seed_assets/videos/{mp4.name}",
                "posterAssetPath": f"tools/seed_assets/videos/{poster.name}",
                "fileName": mp4.name,
                "title": title,
                "mediaType": "video",
                "width": pw,
                "height": ph,
                "durationMs": 7000,
                "codec": "H.264 / MP4",
                "sizeBytes": mp4.stat().st_size,
                "capturedAt": dt,
                "license": "Public domain",
                "author": author,
                "sourceUrl": src_url,
            }
        )
        print(f"Saved {mp4.name} ({pw}x{ph}, {mp4.stat().st_size} bytes)")

    catalog["videos"] = videos
    CAT_PATH.write_text(json.dumps(catalog, indent=2), encoding="utf-8")

    lic_text = LIC_PATH.read_text(encoding="utf-8")
    marker = "## Video Clips"
    if marker in lic_text:
        lic_text = lic_text.split(marker, 1)[0].rstrip() + "\n\n" + marker + "\n\n| File | Title | Dimensions | Licence | Author | Source |\n| --- | --- | --- | --- | --- | --- |\n"
    for v in videos:
        lic_text += (
            f"| `{v['fileName']}` | {v['title']} | {v['width']}x{v['height']} | "
            f"{v['license']} | {v['author']} | {v['sourceUrl']} |\n"
        )
    LIC_PATH.write_text(lic_text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
