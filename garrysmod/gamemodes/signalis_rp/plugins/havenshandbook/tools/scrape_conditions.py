#!/usr/bin/env python3
"""Expand Player Core condition articles from AONSRD Conditions index."""

from __future__ import annotations

import json
import re
import time
import urllib.request
from pathlib import Path

import scrape_player_core as spc

BASE = spc.BASE
OUT_DIR = spc.OUT_DIR
INVENTORY_PATH = spc.INVENTORY_PATH


def main() -> None:
    print("Fetching Conditions index…")
    html = spc.fetch(BASE + "/Conditions")
    Path(spc.ROOT / "tools" / "_conditions_debug.html").write_text(html, encoding="utf-8")

    # AON often lists conditions as /Conditions/Name or similar
    patterns = [
        r'href="(/Conditions/([A-Za-z0-9_\-%]+))"[^>]*>([^<]+)</a>',
        r'href="(/conditions/([A-Za-z0-9_\-%]+))"[^>]*>([^<]+)</a>',
        r'href="(https://2e\.aonsrd\.com/Conditions/([A-Za-z0-9_\-%]+))"[^>]*>([^<]+)</a>',
    ]
    found: list[tuple[str, str, str]] = []
    for pat in patterns:
        for m in re.finditer(pat, html, re.I):
            found.append((m.group(1), m.group(2), m.group(3).strip()))

    # Also try rules pages that mention condition in the appendix page we already have
    appendix = OUT_DIR / "sh_pc_cond_appendix.lua"
    if appendix.exists():
        # fetch appendix URL from inventory
        inv = json.loads(INVENTORY_PATH.read_text(encoding="utf-8"))
        hub = next((e for e in inv if e["id"] == "pc_cond_appendix"), None)
        if hub:
            hub_html = spc.fetch(hub["url"])
            for m in re.finditer(r'href="(/Conditions/([^"]+))"[^>]*>([^<]+)</a>', hub_html, re.I):
                found.append((m.group(1), m.group(2), m.group(3).strip()))
            for m in re.finditer(r'href="(/rules/(\d+)-([^"]+))"[^>]*>([^<]+)</a>', hub_html):
                title = m.group(4).strip()
                # individual condition rule pages sometimes live under /rules/
                if len(title) < 3:
                    continue
                found.append((m.group(1), m.group(3), title))

    # Deduplicate by title
    by_title = {}
    skip = {"conditions", "home", "condition values", "overriding conditions", "appendix"}
    for href, slug, title in found:
        key = title.lower().strip()
        if key in skip or not key:
            continue
        if href.startswith("http"):
            url = href
        else:
            url = BASE + href
        by_title[key] = {"href": href if href.startswith("/") else href.replace(BASE, ""), "url": url, "slug": slug, "title": title}

    print(f"Found {len(by_title)} condition pages")
    for t in sorted(by_title)[:20]:
        print(" ", by_title[t]["title"], by_title[t]["url"])

    inv = json.loads(INVENTORY_PATH.read_text(encoding="utf-8"))
    existing_ids = {e["id"] for e in inv}
    existing_urls = {e["url"] for e in inv}
    order = 9020
    added = 0

    for key, info in sorted(by_title.items(), key=lambda kv: kv[0]):
        order += 1
        art_id = f"pc_cond_{spc.slugify(info['title'])}"
        if art_id in existing_ids:
            continue
        if info["url"] in existing_urls:
            continue
        entry = {
            "href": info["href"],
            "url": info["url"],
            "aon_id": order,
            "slug": spc.slugify(info["title"]).replace("_", "-"),
            "title_raw": info["title"],
            "chapter": 9,
            "chapter_title": "Conditions",
            "id": art_id,
            "display_title": f"Player Core, Conditions: {info['title']}",
            "sort": order,
            "is_hub": False,
        }
        print(f"Scraping {entry['display_title']}")
        try:
            page = spc.fetch(entry["url"])
            text = spc.html_to_text(page)
            if len(text) < 40:
                text = f"(Scrape produced little text.)\nPage: {info['title']}"
            spc.write_article(entry, text)
            inv.append(entry)
            existing_ids.add(art_id)
            existing_urls.add(info["url"])
            added += 1
            time.sleep(0.3)
        except Exception as ex:
            print(" FAIL", ex)

    INVENTORY_PATH.write_text(json.dumps(inv, indent=2), encoding="utf-8")
    print(f"Added {added} condition articles. Inventory now {len(inv)}")


if __name__ == "__main__":
    main()
