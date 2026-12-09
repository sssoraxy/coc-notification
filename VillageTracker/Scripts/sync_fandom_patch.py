#!/usr/bin/env python3
"""Sync a new Clash of Clans level's duration and icon from Fandom into game-data.json.

Usage:
  python3 VillageTracker/Scripts/sync_fandom_patch.py \
    --output-dir build/release-info-stage \
    --data-id 1000070 \
    --fandom-page Blacksmith \
    --level 11 \
    --summary "适配 11 级铁匠铺图标与升级时长"
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import urllib.parse
import urllib.request
from pathlib import Path

API_URL = "https://clashofclans.fandom.com/api.php"
UA = "VillageTracker-GameDataSync/1.0"


def fandom_api(params: dict) -> dict:
    url = API_URL + "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))


def parse_duration_seconds(text: str) -> int:
    total = 0
    for value, unit in re.findall(r"(\d+)\s*([dhms])", text.lower()):
        n = int(value)
        if unit == "d":
            total += n * 86400
        elif unit == "h":
            total += n * 3600
        elif unit == "m":
            total += n * 60
        elif unit == "s":
            total += n
    return total


def fetch_fandom_level(page: str, level: int) -> tuple[int | None, str | None]:
    res = fandom_api({
        "action": "query",
        "titles": page,
        "prop": "revisions|images",
        "rvprop": "content",
        "rvslots": "main",
        "imlimit": "100",
        "format": "json",
        "formatversion": "2",
    })
    page_obj = res["query"]["pages"][0]
    content = page_obj["revisions"][0]["slots"]["main"]["content"]
    lines = content.splitlines()
    duration = None
    for i, line in enumerate(lines):
        prev = lines[i - 1].strip() if i > 0 else ""
        if prev.startswith("|-") and line.strip() in (f"|{level}", f"| {level}"):
            row_lines = []
            for candidate in lines[i + 1 : i + 20]:
                if candidate.strip().startswith("|-") or candidate.strip().startswith("|}"):
                    break
                row_lines.append(candidate)
            window = "\n".join(row_lines)
            m = re.search(r'bTime"\s*\|\s*([0-9dhms ]+)', window)
            if m:
                parsed = parse_duration_seconds(m.group(1))
                if parsed > 0:
                    duration = parsed
                    break

    compact = re.sub(r"[^a-z0-9]", "", page.lower())
    image_title = None
    for img in page_obj.get("images", []):
        title = img.get("title", "")
        norm = re.sub(r"[^a-z0-9]", "", title.lower())
        if norm == f"file{compact}{level}png":
            image_title = title
            break

    image_url = None
    if image_title:
        info = fandom_api({
            "action": "query",
            "titles": image_title,
            "prop": "imageinfo",
            "iiprop": "url",
            "format": "json",
            "formatversion": "2",
        })
        items = info["query"]["pages"][0].get("imageinfo", [])
        if items:
            image_url = items[0].get("url")
    return duration, image_url


def download_png(url: str, destination: Path) -> bool:
    candidates = [
        url,
        "https://wsrv.nl/?url=" + urllib.parse.quote(url.replace("https://", ""), safe="/:?=&") + "&output=png",
    ]
    for candidate in candidates:
        try:
            req = urllib.request.Request(candidate, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=20) as resp:
                data = resp.read()
            if resp.status == 200 and data.startswith(b"\x89PNG\r\n\x1a\n"):
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(data)
                return True
        except Exception:
            continue
    return False


def main() -> None:
    parser = argparse.ArgumentParser(description="Update game-data.json from Clash of Clans Fandom API.")
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--data-id", required=True, type=int)
    parser.add_argument("--level", type=int, default=0)
    parser.add_argument("--fandom-page", default="")
    parser.add_argument("--duration", type=int, default=0, help="Optional manual duration in seconds")
    parser.add_argument("--name-zh", default="")
    parser.add_argument("--name-en", default="")
    parser.add_argument("--summary", required=True)
    args = parser.parse_args()

    args.output_dir.mkdir(parents=True, exist_ok=True)
    patch_file = args.output_dir / "game-data.json"
    if patch_file.exists():
        patch = json.loads(patch_file.read_text(encoding="utf-8"))
    else:
        patch = {"schema": 1, "version": 0, "summary": "", "names_zh": {}, "names_en": {}, "durations": {}, "icons": {}}

    duration = args.duration or None
    image_url = None
    if args.fandom_page and args.level > 0:
        fetched_duration, fetched_image = fetch_fandom_level(args.fandom_page, args.level)
        duration = duration or fetched_duration
        image_url = fetched_image

    key = str(args.data_id)
    if args.name_zh:
        patch.setdefault("names_zh", {})[key] = args.name_zh
    if args.name_en:
        patch.setdefault("names_en", {})[key] = args.name_en
    if duration and args.level > 0:
        patch.setdefault("durations", {}).setdefault(key, {})[str(args.level)] = duration

    if image_url and args.level > 0:
        icon_key = f"{args.data_id}_{args.level}"
        rel_path = f"icons/{icon_key}.png"
        if download_png(image_url, args.output_dir / rel_path):
            patch.setdefault("icons", {})[icon_key] = rel_path

    patch["schema"] = 1
    patch["version"] = int(patch.get("version", 0)) + 1
    patch["summary"] = args.summary
    patch["updated_at"] = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    patch_file.write_text(json.dumps(patch, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {patch_file} (version {patch['version']}, duration={duration})")


if __name__ == "__main__":
    main()
