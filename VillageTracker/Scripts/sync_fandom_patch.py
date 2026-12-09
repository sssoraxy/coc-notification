#!/usr/bin/env python3
"""Sync Clash of Clans game data hot updates from Fandom into game-data.json.

Supports two modes:
  1. Zero-input automatic mode (--auto): reads ItemNames.swift, compares ClashKing
     static_data.json against Fandom Wiki pages, and automatically fills in any
     newly released levels' durations and missing icons.
  2. Manual override mode (--data-id ...): explicitly add/override a specific item.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path

API_URL = "https://clashofclans.fandom.com/api.php"
CLASHKING_STATIC = "https://assets.clashk.ing/static_data.json"
UA = "VillageTracker-GameDataSync/1.0"
ROOT = Path(__file__).resolve().parents[2]
ITEM_NAMES_SWIFT = ROOT / "VillageTracker/Core/ItemNames.swift"


def fandom_api(params: dict) -> dict:
    url = API_URL + "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=25) as resp:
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


def parse_item_names(swift_path: Path) -> tuple[dict[int, str], dict[int, str]]:
    text = swift_path.read_text(encoding="utf-8")
    eng_block = re.search(r"static let english: \[Int: String\] = \[(.*?)\n    \]", text, re.S)
    zh_block = re.search(r"static let chinese: \[Int: String\] = \[(.*?)\n    \]", text, re.S)
    pair_re = re.compile(r"(\d+)\s*:\s*\"([^\"]+)\"")
    english = {int(k): v for k, v in pair_re.findall(eng_block.group(1))} if eng_block else {}
    chinese = {int(k): v for k, v in pair_re.findall(zh_block.group(1))} if zh_block else {}
    return english, chinese


def fetch_clashking_catalog() -> dict[int, tuple[int, str]]:
    """Return dataID -> (max_level, village) from ClashKing static_data.json."""
    req = urllib.request.Request(CLASHKING_STATIC, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=25) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    catalog: dict[int, tuple[int, str]] = {}

    def walk(node: object, depth: int = 0) -> None:
        if depth > 7:
            return
        if isinstance(node, list):
            for item in node:
                walk(item, depth + 1)
            return
        if not isinstance(node, dict):
            return
        item_id = node.get("_id") or node.get("id")
        levels = node.get("levels")
        if isinstance(item_id, int) and item_id > 999999 and isinstance(levels, list) and levels:
            max_lvl = 0
            for idx, lv in enumerate(levels):
                if not isinstance(lv, dict):
                    continue
                lvl_num = lv.get("level") or lv.get("lvl") or (idx + 1)
                if isinstance(lvl_num, int):
                    max_lvl = max(max_lvl, lvl_num)
            village = str(node.get("village") or "home")
            if max_lvl > 0:
                prev = catalog.get(item_id)
                if prev is None or max_lvl > prev[0]:
                    catalog[item_id] = (max_lvl, village)
        for val in node.values():
            if isinstance(val, (dict, list)):
                walk(val, depth + 1)

    walk(data)
    return catalog


def extract_levels_from_wikitext(content: str) -> tuple[dict[int, int], int]:
    """Parse (level -> duration_seconds, min_table_level) from a Fandom wikitext page."""
    lines = content.splitlines()
    found: dict[int, int] = {}
    min_table_level: int | None = None
    time_re = re.compile(r'class="[^"]*\b[br]Time\b[^"]*"\s*\|\s*([0-9dhms ]+)', re.I)
    level_re = re.compile(r"^\|\s*(\d+)\s*(?:\|\||$)")
    i = 0
    while i < len(lines):
        if lines[i].strip().startswith("|-"):
            # Find first non-empty line after |-
            j = i + 1
            while j < len(lines) and not lines[j].strip():
                j += 1
            if j < len(lines):
                m_lvl = level_re.match(lines[j].strip())
                if m_lvl:
                    lvl = int(m_lvl.group(1))
                    row_lines = [lines[j]]
                    k = j + 1
                    while k < len(lines) and k < j + 20:
                        stripped = lines[k].strip()
                        if stripped.startswith("|-") or stripped.startswith("|}"):
                            break
                        row_lines.append(lines[k])
                        k += 1
                    row_text = "\n".join(row_lines)
                    m_time = time_re.search(row_text)
                    if min_table_level is None or lvl < min_table_level:
                        if m_time or "N/A" in row_text or "None" in row_text or "—" in row_text:
                            min_table_level = lvl
                    if m_time:
                        sec = parse_duration_seconds(m_time.group(1))
                        if 60 <= sec <= 30 * 86400:
                            found[lvl] = sec
                    i = k
                    continue
        i += 1
    return found, (min_table_level if min_table_level is not None else 1)


def resolve_subpage(content: str, village: str) -> str | None:
    target = "Builder Base" if village == "builderBase" else "Home Village"
    m = re.search(rf"\{{\{{:([^}}]+/{re.escape(target)})\}}\}}", content)
    if m:
        return m.group(1).strip()
    m2 = re.search(r"#REDIRECT\s*\[\[([^\]]+)\]\]", content, re.I)
    if m2:
        return m2.group(1).split("#")[0].strip()
    return None


def fetch_pages_batch(titles: list[str]) -> dict[str, str]:
    result: dict[str, str] = {}
    unique = list(dict.fromkeys(titles))
    for start in range(0, len(unique), 45):
        chunk = unique[start : start + 45]
        res = fandom_api({
            "action": "query",
            "titles": "|".join(chunk),
            "prop": "revisions",
            "rvprop": "content",
            "rvslots": "main",
            "redirects": "1",
            "format": "json",
            "formatversion": "2",
        })
        query = res.get("query", {})
        norm_map = {n["from"]: n["to"] for n in query.get("normalized", [])}
        redir_map = {r["from"]: r["to"] for r in query.get("redirects", [])}
        by_title: dict[str, str] = {}
        for page in query.get("pages", []):
            revs = page.get("revisions")
            if revs:
                by_title[page["title"]] = revs[0]["slots"]["main"]["content"]
        for raw in chunk:
            cur = norm_map.get(raw, raw)
            cur = redir_map.get(cur, cur)
            if cur in by_title:
                result[raw] = by_title[cur]
    return result


def find_fandom_level_image(page_title: str, level: int, content: str) -> str | None:
    # 1. Try gallery pattern: [[File:Foo11.png|...]] ... Level 11
    gallery_match = re.search(
        rf"\[\[(File:[^|\]]+\.png)[^\]]*\]\][^\n]*Level\s*{level}\b",
        content,
        re.I,
    )
    image_title = gallery_match.group(1) if gallery_match else None

    # 2. Fallback: query page images for exact <PageName><level>.png
    if not image_title:
        res = fandom_api({
            "action": "query",
            "titles": page_title,
            "prop": "images",
            "imlimit": "100",
            "format": "json",
            "formatversion": "2",
        })
        pages = res.get("query", {}).get("pages", [])
        base_name = page_title.split("/")[0]
        compact = re.sub(r"[^a-z0-9]", "", base_name.lower())
        for img in (pages[0].get("images", []) if pages else []):
            title = img.get("title", "")
            norm = re.sub(r"[^a-z0-9]", "", title.lower())
            if norm in (f"file{compact}{level}png", f"file{compact}level{level}png"):
                image_title = title
                break

    if not image_title:
        return None
    info = fandom_api({
        "action": "query",
        "titles": image_title,
        "prop": "imageinfo",
        "iiprop": "url",
        "format": "json",
        "formatversion": "2",
    })
    items = info.get("query", {}).get("pages", [{}])[0].get("imageinfo", [])
    return items[0].get("url") if items else None


def clashking_icon_exists(data_id: int, name_en: str, level: int, village: str) -> bool:
    group = data_id // 1_000_000
    if group not in (1, 12):
        return True
    slug = "".join(ch for ch in name_en.lower().replace(" ", "_") if ch not in ".?'’")
    section = "buildings" if group == 1 else "traps"
    v_path = "builder-base" if village == "builderBase" else "home-village"
    url = f"https://assets.clashk.ing/{section}/{v_path}/{slug}/level_{level}.webp"
    try:
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=8) as resp:
            return resp.status == 200
    except Exception:
        return False


def fetch_fandom_level(page: str, level: int) -> tuple[int | None, str | None]:
    pages = fetch_pages_batch([page])
    content = pages.get(page, "")
    if not content:
        return None, None
    levels, _ = extract_levels_from_wikitext(content)
    duration = levels.get(level)
    image_url = find_fandom_level_image(page, level, content)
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


def run_auto_sync(output_dir: Path, custom_summary: str) -> None:
    english, chinese = parse_item_names(ITEM_NAMES_SWIFT)
    catalog = fetch_clashking_catalog()

    # Only scan tracked upgradeable groups (buildings, troops, traps, spells, heroes, pets).
    # Skip non-upgradeable 1-level buildings (e.g. Builder Base Army Camp / Battle Machine altar).
    tracked = [
        (item_id, english[item_id], catalog[item_id][0], catalog[item_id][1])
        for item_id in sorted(catalog)
        if item_id in english
        and (item_id // 1_000_000) in (1, 4, 12, 26, 28, 73)
        and not ((item_id // 1_000_000) == 1 and catalog[item_id][0] <= 1)
    ]
    print(f"Scanning {len(tracked)} items against Fandom Wiki...")

    initial_pages = fetch_pages_batch([name for _, name, _, _ in tracked])
    subpage_requests: dict[int, str] = {}
    for item_id, name, _, village in tracked:
        content = initial_pages.get(name, "")
        if content:
            sub = resolve_subpage(content, village)
            if sub:
                subpage_requests[item_id] = sub

    subpages = fetch_pages_batch(list(subpage_requests.values())) if subpage_requests else {}

    patch_file = output_dir / "game-data.json"
    if patch_file.exists():
        patch = json.loads(patch_file.read_text(encoding="utf-8"))
    else:
        patch = {"schema": 1, "version": 0, "summary": "", "names_zh": {}, "names_en": {}, "durations": {}, "icons": {}}

    before_state = json.dumps(
        {k: patch.get(k, {}) for k in ("names_zh", "names_en", "durations", "icons")},
        sort_keys=True,
    )

    new_labels: list[str] = []
    for item_id, name_en, ck_max, village in tracked:
        page_title = subpage_requests.get(item_id, name_en)
        content = subpages.get(page_title) if item_id in subpage_requests else initial_pages.get(name_en, "")
        if not content:
            continue
        levels, min_table_level = extract_levels_from_wikitext(content)
        # Builder Base 2.0 troops/heroes start at unlock level > 1 on Fandom,
        # while ClashKing indexes their levels starting from 1.
        level_offset = (min_table_level - 1) if (village == "builderBase" and min_table_level > 1) else 0
        effective_ck_max = ck_max + level_offset
        for lvl in sorted(levels):
            # Only patch levels newer than ClashKing, bounded to avoid bad parses.
            if lvl <= effective_ck_max or lvl > effective_ck_max + 3:
                continue
            duration = levels[lvl]
            key = str(item_id)
            lvl_key = str(lvl)
            durations_map = patch.setdefault("durations", {}).setdefault(key, {})
            changed_item = False
            if durations_map.get(lvl_key) != duration:
                durations_map[lvl_key] = duration
                changed_item = True

            icon_key = f"{item_id}_{lvl}"
            if (item_id // 1_000_000) in (1, 12) and icon_key not in patch.get("icons", {}):
                if not clashking_icon_exists(item_id, name_en, lvl, village):
                    img_url = find_fandom_level_image(page_title, lvl, content)
                    if img_url and download_png(img_url, output_dir / f"icons/{icon_key}.png"):
                        patch.setdefault("icons", {})[icon_key] = f"icons/{icon_key}.png"
                        changed_item = True

            if changed_item:
                zh_name = chinese.get(item_id, name_en)
                new_labels.append(f"{lvl} 级{zh_name}")
                print(f"  + {lvl} 级{zh_name} ({item_id}): {duration}s")

    after_state = json.dumps(
        {k: patch.get(k, {}) for k in ("names_zh", "names_en", "durations", "icons")},
        sort_keys=True,
    )
    if after_state == before_state:
        print("Already up to date; no new game data changes found.")
        return

    if custom_summary:
        summary = custom_summary
    elif len(new_labels) == 1:
        summary = f"适配 {new_labels[0]}图标与升级时长"
    elif len(new_labels) <= 3:
        summary = "适配 " + "、".join(new_labels)
    else:
        summary = f"适配 {new_labels[0]}、{new_labels[1]} 等 {len(new_labels)} 项游戏资料更新"

    patch["schema"] = 1
    patch["version"] = int(patch.get("version", 0)) + 1
    patch["summary"] = summary
    patch["updated_at"] = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    output_dir.mkdir(parents=True, exist_ok=True)
    patch_file.write_text(json.dumps(patch, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {patch_file} -> version {patch['version']} ({summary})")


def main() -> None:
    parser = argparse.ArgumentParser(description="Update game-data.json from Clash of Clans Fandom API.")
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--auto", action="store_true", help="Automatically scan Fandom vs ClashKing for new levels")
    parser.add_argument("--data-id", type=int, default=0)
    parser.add_argument("--level", type=int, default=0)
    parser.add_argument("--fandom-page", default="")
    parser.add_argument("--duration", type=int, default=0, help="Optional manual duration in seconds")
    parser.add_argument("--name-zh", default="")
    parser.add_argument("--name-en", default="")
    parser.add_argument("--summary", default="")
    args = parser.parse_args()

    if args.auto or args.data_id <= 0:
        run_auto_sync(args.output_dir, args.summary.strip())
        return

    if not args.summary.strip():
        sys.exit("--summary is required in manual mode")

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
