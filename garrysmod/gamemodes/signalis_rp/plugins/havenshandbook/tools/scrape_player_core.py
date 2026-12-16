#!/usr/bin/env python3
"""Scrape Starfinder 2e Player Core Rules pages from AONSRD into handbook Lua articles.

Bodies use a lightweight markup the client handbook UI understands:

  {{h1}}Title
  {{h2}}Section
  {{h3}}Subsection
  {{source}}Player Core pg. 5
  {{p}}Paragraph text. **Bold lead** stays marked for the client.
  {{box:Sidebar Name}}
  Sidebar body paragraphs…
  {{/box}}
"""

from __future__ import annotations

import argparse
import html as html_lib
import json
import re
import time
import urllib.request
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "articles" / "player_core"
INVENTORY_PATH = ROOT / "tools" / "player_core_inventory.json"
BASE = "https://2e.aonsrd.com"
UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
)
CREDIT = (
    "Text from Archives of Nethys (Starfinder 2e). Starfinder © Paizo Inc. "
    "Presented for player reference with credit; prefer the linked page for the canonical layout."
)

# Site chrome / nav that must never land in article bodies.
CHROME_HTML_RES = (
    r"(?is)<div[^>]*class=\"[^\"]*agreement-banner[^\"]*\"[^>]*>.*?</div>\s*(?:<hr[^>]*>)?",
    r"(?is)<div[^>]*class=\"[^\"]*page-navigation-wrapper[^\"]*\"[^>]*>.*?</div>\s*(?:<hr[^>]*>)?",
    r"(?is)<div[^>]*class=\"[^\"]*rule-ancestors[^\"]*\"[^>]*>.*?</div>",
    r"(?is)<div[^>]*class=\"[^\"]*sibling-navigation[^\"]*\"[^>]*>.*?</div>",
    r"(?is)<div[^>]*id=\"sidebar\"[^>]*>.*?</div>",
    r"(?is)<div[^>]*class=\"[^\"]*ui left sidebar[^\"]*\"[^>]*>.*?</div>",
    r"(?is)<footer[^>]*>.*?</footer>",
    r"(?is)<nethys-search[^>]*>.*?</nethys-search>",
    r"(?is)<div[^>]*id=\"searchModal\"[^>]*>.*?</div>",
    r"(?is)<(script|style|noscript|nav|header)[^>]*>.*?</\1>",
)

JUNK_LINE_RES = (
    re.compile(r"(?i)^Paizo\s*&.*Moving Forward Together"),
    re.compile(r"(?i)^Rules Index\s*GM Screen\s*Players Guide"),
    re.compile(r"(?i)^Archives of Nethys"),
    re.compile(r"(?i)^Starfinder 2nd Edition Database"),
    re.compile(r"(?i)^Subscribe to the Archives"),
    re.compile(r"(?i).+>>\s*$"),  # sibling "Next >>" crumbs
    re.compile(r"(?i)^Chapter\s+\d+\s*:"),  # breadcrumb leftovers
    re.compile(r"(?i)^Player Core\s+Chapter\s+\d+"),
    re.compile(r"(?i)^Basics of Play\s*$"),
    re.compile(r"(?i)^Settings\s*$"),
    re.compile(r"(?i)^paint\s*brush", re.I),
)


def fetch(url: str) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "text/html"})
    with urllib.request.urlopen(req, timeout=45) as resp:
        return resp.read().decode("utf-8", errors="ignore")


def strip_chrome_html(raw: str) -> str:
    html = raw
    for pat in CHROME_HTML_RES:
        html = re.sub(pat, " ", html)
    return html


def clean_inline_text(text: str) -> str:
    text = html_lib.unescape(text or "")
    text = text.replace("\xa0", " ")
    text = re.sub(r"[ \t]+", " ", text)
    # Fix scraper-ish spaces before punctuation / after opens.
    text = re.sub(r"\s+([,.;:!?\u2019\u201d\)\]\}])", r"\1", text)
    text = re.sub(r"([\(\[\{“‘])\s+", r"\1", text)
    text = re.sub(r"\s+(/\s*)", r"\1", text)
    return text.strip()


def inline_html_to_paragraphs(fragment: str) -> list[str]:
    """Convert a rule-body HTML fragment into paragraph strings."""
    if not fragment:
        return []

    html = fragment
    # Preserve emphasis for the client renderer.
    html = re.sub(r"(?is)<(strong|b)\b[^>]*>(.*?)</\1>", r"**\2**", html)
    html = re.sub(r"(?is)<(em|i)\b[^>]*>(.*?)</\1>", r"*\2*", html)
    html = re.sub(r"(?is)<br\s*/?\s*>\s*<br\s*/?\s*>", "\n\n", html)
    html = re.sub(r"(?is)<br\s*/?\s*>", "\n", html)
    html = re.sub(r"(?is)</p\s*>", "\n\n", html)
    html = re.sub(r"(?is)<p\b[^>]*>", "", html)
    html = re.sub(r"(?is)<li\b[^>]*>", "• ", html)
    html = re.sub(r"(?is)</li\s*>", "\n", html)
    html = re.sub(r"(?is)<[^>]+>", "", html)
    html = clean_inline_text(html)
    # Re-split paragraphs after cleanup (cleanup collapses whitespace across lines).
    # Restore intentional breaks that survived as \n.
    parts = re.split(r"\n\s*\n", html.replace("\r\n", "\n"))
    out: list[str] = []
    for part in parts:
        part = re.sub(r"[ \t]*\n[ \t]*", " ", part)
        part = clean_inline_text(part)
        if part and not is_junk_line(part):
            out.append(part)
    return out


def is_junk_line(line: str) -> bool:
    s = clean_inline_text(line)
    if not s:
        return True
    for rx in JUNK_LINE_RES:
        if rx.search(s):
            return True
    return False


class StructuredExtractor(HTMLParser):
    """Walk AON rule pages and emit handbook markup blocks."""

    def __init__(self) -> None:
        super().__init__()
        self.blocks: list[tuple[str, str]] = []  # (kind, payload)
        self._skip = 0
        self._capture = False
        self._mode: str | None = None  # title_h1/h2/h3, source, body, box_name, box_body
        self._buf: list[str] = []
        self._heading_level = 1
        self._box_title = ""
        self._box_body_html: list[str] = []
        self._body_html: list[str] = []
        self._in_a = False
        self._seen_heading = False
        self._ignore_div_classes = {
            "sources",
            "sidebars",
            "sidebar",
            "rule-body",
            "page-navigation-wrapper",
            "page-navigation-group",
            "page-navigation-item",
            "rule-ancestors",
            "sibling-navigation",
            "agreement-banner-wrapper",
            "agreement-banner",
            "hide-on-print",
        }

    def _classes(self, attrs) -> str:
        return dict(attrs).get("class", "") or ""

    def _id(self, attrs) -> str:
        return dict(attrs).get("id", "") or ""

    def handle_starttag(self, tag, attrs):
        attrs_d = dict(attrs)
        cls = self._classes(attrs)
        tid = self._id(attrs)

        if tag in {"script", "style", "nav", "header", "footer", "noscript"}:
            self._skip += 1
            return
        if self._skip:
            return

        # Theme / left chrome sidebar
        if tid == "sidebar" or ("sidebar" in cls and "left" in cls and "sidebar-nonfloating" not in cls):
            self._skip += 1
            return

        class_set = set(cls.split())

        if tag == "main" or tid == "main" or (tag == "div" and ("rule" in class_set or "condition" in class_set)):
            self._capture = True

        if not self._capture:
            return

        # Nested rule titles
        if tag in {"h1", "h2", "h3"} and "title" in class_set:
            self._flush()
            self._mode = "title"
            self._heading_level = int(tag[1])
            self._buf = []
            self._seen_heading = True
            return

        if tag == "div" and "sources" in class_set:
            self._flush()
            self._mode = "source"
            self._buf = []
            return

        if tag == "div" and "rule-body-description" in class_set:
            self._flush()
            self._mode = "body"
            self._body_html = []
            return

        if tag == "div" and "sidebar-name" in class_set:
            if self._mode == "body":
                self._flush()
            self._mode = "box_name"
            self._buf = []
            return

        if tag == "div" and "sidebar-content" in class_set:
            self._mode = "box_body"
            self._box_body_html = []
            return

        # Condition pages (and some rules) put body text in a bare <div> after the source line.
        if (
            tag == "div"
            and self._seen_heading
            and self._mode is None
            and not (class_set & self._ignore_div_classes)
            and "rule" not in class_set
            and "condition" not in class_set
        ):
            self._flush()
            self._mode = "body"
            self._body_html = []
            return

        if self._mode == "body":
            # Keep a simplified HTML stream for paragraph splitting.
            if tag == "br":
                self._body_html.append("<br/>")
            elif tag in {"b", "strong", "i", "em", "p", "li"}:
                self._body_html.append(f"<{tag}>")
            return

        if self._mode == "box_body":
            if tag == "br":
                self._box_body_html.append("<br/>")
            elif tag in {"b", "strong", "i", "em", "p", "li"}:
                self._box_body_html.append(f"<{tag}>")
            return

        if tag == "a":
            self._in_a = True

    def handle_endtag(self, tag):
        if tag in {"script", "style", "nav", "header", "footer", "noscript"}:
            self._skip = max(0, self._skip - 1)
            return

        if self._skip:
            # matching skip from theme sidebar / etc — decrement only for tags we incremented loosely
            if tag in {"div"}:
                # Can't perfectly match; rely on depth via skip counter from start only for skip-start tags
                pass
            return

        if tag == "a":
            self._in_a = False

        if not self._capture:
            return

        if self._mode == "body" and tag in {"b", "strong", "i", "em", "p", "li"}:
            self._body_html.append(f"</{tag}>")
            if tag in {"p", "li"}:
                self._body_html.append("<br/><br/>")
            return

        if self._mode == "box_body" and tag in {"b", "strong", "i", "em", "p", "li"}:
            self._box_body_html.append(f"</{tag}>")
            if tag in {"p", "li"}:
                self._box_body_html.append("<br/><br/>")
            return

        if tag in {"h1", "h2", "h3"} and self._mode == "title":
            self._flush()
            return

        if tag == "div":
            if self._mode in {"source", "body", "box_name", "box_body"}:
                self._flush()

    def handle_data(self, data):
        if self._skip or not self._capture:
            return
        if self._mode == "body":
            self._body_html.append(data)
            return
        if self._mode == "box_body":
            self._box_body_html.append(data)
            return
        if self._mode in {"title", "source", "box_name"}:
            self._buf.append(data)

    def _flush(self) -> None:
        mode = self._mode
        self._mode = None

        if mode == "title":
            text = clean_inline_text("".join(self._buf))
            self._buf = []
            if text and not is_junk_line(text):
                kind = {1: "h1", 2: "h2", 3: "h3"}.get(self._heading_level, "h2")
                self.blocks.append((kind, text))
            return

        if mode == "source":
            text = clean_inline_text("".join(self._buf))
            self._buf = []
            text = re.sub(r"(?i)^Source\s*", "", text).strip()
            if text:
                self.blocks.append(("source", text))
            return

        if mode == "body":
            paras = inline_html_to_paragraphs("".join(self._body_html))
            self._body_html = []
            for p in paras:
                self.blocks.append(("p", p))
            return

        if mode == "box_name":
            self._box_title = clean_inline_text("".join(self._buf))
            self._buf = []
            return

        if mode == "box_body":
            paras = inline_html_to_paragraphs("".join(self._box_body_html))
            self._box_body_html = []
            title = self._box_title or "Note"
            self._box_title = ""
            body = "\n\n".join(paras)
            if body or title:
                self.blocks.append(("box", f"{title}\n{body}".rstrip()))
            return


def blocks_to_markup(blocks: list[tuple[str, str]]) -> str:
    lines: list[str] = []
    for kind, payload in blocks:
        if kind in {"h1", "h2", "h3", "source", "p"}:
            lines.append(f"{{{{{kind}}}}}{payload}")
        elif kind == "box":
            title, _, body = payload.partition("\n")
            lines.append(f"{{{{box:{title.strip()}}}}}")
            if body.strip():
                lines.append(body.strip())
            lines.append("{{/box}}")
        lines.append("")  # blank line between blocks for readability in lua
    return "\n".join(lines).strip()


def html_to_markup(raw_html: str) -> str:
    html = strip_chrome_html(raw_html)
    # Prefer <main> to avoid leftover shell text.
    m = re.search(r"(?is)<main\b[^>]*>(.*?)</main>", html)
    chunk = m.group(1) if m else html

    parser = StructuredExtractor()
    try:
        parser.feed(chunk)
        parser._flush()
    except Exception:
        pass

    markup = blocks_to_markup(parser.blocks)
    if len(re.sub(r"\{\{[^}]+\}\}", "", markup).strip()) >= 40:
        return markup

    # Fallback: plain text with paragraph breaks, still cleaned.
    return html_to_plain_fallback(chunk)


def html_to_plain_fallback(html: str) -> str:
    html = re.sub(r"(?is)<br\s*/?\s*>\s*<br\s*/?\s*>", "\n\n", html)
    html = re.sub(r"(?is)<br\s*/?\s*>", "\n", html)
    html = re.sub(r"(?is)</p>", "\n\n", html)
    html = re.sub(r"(?is)<[^>]+>", " ", html)
    text = clean_inline_text(html_lib.unescape(html))
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n[ \t]+", "\n", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    paras = []
    for block in re.split(r"\n\s*\n", text):
        block = clean_inline_text(block)
        if block and not is_junk_line(block):
            paras.append(f"{{{{p}}}}{block}")
    return "\n\n".join(paras)


# Back-compat alias used by scrape_conditions.py
def html_to_text(html: str) -> str:
    return html_to_markup(html)


def slugify(title: str) -> str:
    s = title.lower()
    s = re.sub(r"['’]", "", s)
    s = re.sub(r"[^a-z0-9]+", "_", s)
    return s.strip("_")[:80]


def lua_long_string(s: str) -> str:
    if "]=]" in s:
        s = s.replace("]=]", "] =]")
    return "[=[\n" + s + "\n]=]"


def parse_player_core_toc(html: str) -> list[dict]:
    m = re.search(
        r"Player Core</summary>(.*?)(?:GM Core|Galaxy Guide|NPC Core|Player Core 2|Critical Fumble Deck|</details>)",
        html,
        re.S | re.I,
    )
    block = m.group(1) if m else html
    entries: list[dict] = []
    current_chapter = 0
    current_chapter_title = ""
    page_order = 0

    for ch in re.finditer(
        r'<a class="link" href="(/rules/(\d+)-([^"]+))"[^>]*>(.*?)</a>(.*?)(?=<div class="rules-source-outline-chapter">|\Z)',
        block,
        re.S,
    ):
        href, num, slug, title, rest = ch.group(1), ch.group(2), ch.group(3), ch.group(4), ch.group(5)
        title = re.sub(r"<[^>]+>", "", title).strip()
        is_conditions = title.lower().startswith("conditions")
        if title.lower().startswith("chapter"):
            cm = re.match(r"Chapter\s+(\d+)\s*:\s*(.*)", title, re.I)
            current_chapter = int(cm.group(1)) if cm else current_chapter + 1
            current_chapter_title = cm.group(2).strip() if cm else title
            page_order = 0
            sort_base = current_chapter * 1000
            art_id = f"pc_c{current_chapter}_{slugify(current_chapter_title)}"
            display = f"Player Core, Chapter {current_chapter}: {current_chapter_title}"
        elif is_conditions:
            current_chapter = 9
            current_chapter_title = "Conditions"
            page_order = 0
            sort_base = 9000
            art_id = "pc_cond_appendix"
            display = "Player Core, Conditions: Appendix"
        else:
            continue

        entries.append(
            {
                "href": href,
                "url": BASE + href,
                "aon_id": int(num),
                "slug": slug,
                "title_raw": title,
                "chapter": current_chapter,
                "chapter_title": current_chapter_title,
                "id": art_id,
                "display_title": display,
                "sort": sort_base + page_order,
                "is_hub": True,
            }
        )

        for li in re.finditer(
            r'<a class="link" href="(/rules/(\d+)-([^"]+))"[^>]*>(.*?)</a>',
            rest,
            re.S,
        ):
            lhref, lnum, lslug, ltitle = li.group(1), li.group(2), li.group(3), li.group(4)
            ltitle = re.sub(r"<[^>]+>", "", ltitle).strip()
            if ltitle.lower().startswith("chapter") or ltitle.lower().startswith("conditions appendix"):
                continue
            page_order += 1
            if current_chapter == 9 or is_conditions:
                art_id = f"pc_cond_{slugify(ltitle)}"
                display = f"Player Core, Conditions: {ltitle}"
                sort_val = 9000 + page_order
            else:
                art_id = f"pc_c{current_chapter}_{slugify(ltitle)}"
                display = f"Player Core, Chapter {current_chapter}: {ltitle}"
                sort_val = current_chapter * 1000 + page_order
            entries.append(
                {
                    "href": lhref,
                    "url": BASE + lhref,
                    "aon_id": int(lnum),
                    "slug": lslug,
                    "title_raw": ltitle,
                    "chapter": current_chapter,
                    "chapter_title": current_chapter_title,
                    "id": art_id,
                    "display_title": display,
                    "sort": sort_val,
                    "is_hub": False,
                }
            )

    seen = set()
    unique = []
    for e in entries:
        if e["id"] in seen:
            e["id"] = e["id"] + "_" + str(e["aon_id"])
        seen.add(e["id"])
        unique.append(e)
    return unique


def write_article(entry: dict, body: str) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    footer = f"\n\n{{{{credit}}}}Source: {entry['url']}\n{CREDIT}"
    full = body.strip() + footer
    display_title = html_lib.unescape(entry["display_title"])
    title_raw = html_lib.unescape(entry["title_raw"])
    chapter_title = html_lib.unescape(entry["chapter_title"])
    keywords = " ".join(
        [
            title_raw,
            chapter_title,
            "player core aonsrd sf2e",
            entry["slug"].replace("-", " "),
        ]
    )
    lua = f'''ix.handbook.Register({{
	id = "{entry["id"]}",
	category = "player_core",
	categoryName = "Player Core",
	categorySort = 20,
	sort = {entry["sort"]},
	title = {json.dumps(display_title)},
	icon = "models/catps_office/cat203.mdl",
	keywords = {json.dumps(keywords)},
	sourceUrl = {json.dumps(entry["url"])},
	lazyBody = true,
	body = {lua_long_string(full)},
}})
'''
    path = OUT_DIR / f"sh_{entry['id']}.lua"
    path.write_text(lua, encoding="utf-8")
    return path


def scrape_entries(entries: list[dict], limit: int | None = None) -> tuple[int, int]:
    ok = 0
    fail = 0
    subset = entries[:limit] if limit else entries
    for i, entry in enumerate(subset, 1):
        try:
            print(f"[{i}/{len(subset)}] {entry['display_title']}")
            page = fetch(entry["url"])
            text = html_to_markup(page)
            if len(re.sub(r"\{\{[^}]+\}\}", "", text).strip()) < 40:
                text = f"{{{{p}}}}(Scrape produced little text for this page. Open the source URL.)\n\n{{{{p}}}}Page title: {entry['title_raw']}"
            write_article(entry, text)
            ok += 1
            time.sleep(0.35)
        except Exception as ex:
            fail += 1
            print("  FAIL:", ex)
            write_article(
                entry,
                f"{{{{p}}}}(Failed to scrape automatically: {ex})\n{{{{p}}}}Open the source URL for the full rules text.",
            )
            time.sleep(0.5)
    return ok, fail


def expand_conditions(entries: list[dict]) -> list[dict]:
    cond_entries = [e for e in entries if e["id"].startswith("pc_cond_")]
    if len(cond_entries) < 10:
        hub = next((e for e in entries if e["id"] == "pc_cond_appendix"), None)
        if hub:
            print("Expanding conditions from hub…")
            hub_html = fetch(hub["url"])
            found = re.findall(
                r'href="((?:/Conditions/[^"]+)|(?:/rules/\d+-[^"]+))"[^>]*>([^<]+)</a>',
                hub_html,
                re.I,
            )
            order = 10
            existing_urls = {e["url"] for e in entries}
            for href, title in found:
                title = title.strip()
                if len(title) < 2:
                    continue
                url = BASE + href if href.startswith("/") else href
                if url in existing_urls:
                    continue
                if "/Conditions/" not in href and "condition" not in title.lower():
                    continue
                order += 1
                art_id = f"pc_cond_{slugify(title)}"
                entries.append(
                    {
                        "href": href,
                        "url": url,
                        "aon_id": 9000 + order,
                        "slug": slugify(title).replace("_", "-"),
                        "title_raw": title,
                        "chapter": 9,
                        "chapter_title": "Conditions",
                        "id": art_id,
                        "display_title": f"Player Core, Conditions: {title}",
                        "sort": 9000 + order,
                        "is_hub": False,
                    }
                )
                existing_urls.add(url)

    try:
        print("Fetching /Conditions index…")
        cond_html = fetch(BASE + "/Conditions")
        found = re.findall(r'href="(/Conditions/[^"]+)"[^>]*>([^<]+)</a>', cond_html)
        existing_urls = {e["url"] for e in entries}
        order = max((e["sort"] for e in entries if e["chapter"] == 9), default=9010)
        for href, title in found:
            title = title.strip()
            url = BASE + href
            if url in existing_urls or title.lower() in {"conditions", "home"}:
                continue
            order += 1
            art_id = f"pc_cond_{slugify(title)}"
            if any(e["id"] == art_id for e in entries):
                art_id = art_id + "_" + str(order)
            entries.append(
                {
                    "href": href,
                    "url": url,
                    "aon_id": order,
                    "slug": slugify(title).replace("_", "-"),
                    "title_raw": title,
                    "chapter": 9,
                    "chapter_title": "Conditions",
                    "id": art_id,
                    "display_title": f"Player Core, Conditions: {title}",
                    "sort": order if order >= 9000 else 9000 + (order % 1000),
                    "is_hub": False,
                }
            )
            existing_urls.add(url)
    except Exception as ex:
        print("Conditions index failed:", ex)

    return entries


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--from-inventory", action="store_true", help="Rescrape using existing inventory JSON")
    ap.add_argument("--limit", type=int, default=0, help="Only scrape first N entries (debug)")
    ap.add_argument("--only-id", type=str, default="", help="Only scrape a single article id")
    args = ap.parse_args()

    if args.from_inventory and INVENTORY_PATH.exists():
        entries = json.loads(INVENTORY_PATH.read_text(encoding="utf-8"))
        print(f"Loaded inventory: {len(entries)}")
    else:
        print("Fetching TOC…")
        toc_html = fetch(BASE + "/rules")
        entries = parse_player_core_toc(toc_html)
        print(f"TOC entries: {len(entries)}")
        entries = expand_conditions(entries)
        INVENTORY_PATH.parent.mkdir(parents=True, exist_ok=True)
        INVENTORY_PATH.write_text(json.dumps(entries, indent=2), encoding="utf-8")
        print(f"Inventory written: {len(entries)} -> {INVENTORY_PATH}")

    if args.only_id:
        entries = [e for e in entries if e["id"] == args.only_id]
        if not entries:
            raise SystemExit(f"No inventory entry for id={args.only_id}")

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    limit = args.limit if args.limit > 0 else None
    ok, fail = scrape_entries(entries, limit=limit)
    print(f"Done. ok={ok} fail={fail} out={OUT_DIR}")


if __name__ == "__main__":
    main()
