"""
Sorts by: folder → subfolder → level → name (alphabetical).
"""

from __future__ import annotations

import re
from pathlib import Path

FEATS_ROOT = Path(__file__).resolve().parent.parent / "feats"
OUT_PATH = Path(__file__).resolve().parent / "feats_catalog.txt"

# FEAT.field = "string" or FEAT.field = {"a", "b"} or FEAT.field = 12
RE_STRING = re.compile(
    r'^FEAT\.(?P<key>\w+)\s*=\s*"(?P<val>(?:\\.|[^"\\])*)"',
    re.MULTILINE,
)
RE_NUMBER = re.compile(
    r"^FEAT\.(?P<key>\w+)\s*=\s*(?P<val>-?\d+(?:\.\d+)?)\s*$",
    re.MULTILINE,
)
RE_TABLE = re.compile(
    r"^FEAT\.(?P<key>\w+)\s*=\s*\{(?P<body>[^}]*)\}",
    re.MULTILINE,
)


def parse_lua_string(raw: str) -> str:
    return (
        raw.replace(r"\"", '"')
        .replace(r"\\", "\\")
        .replace(r"\n", "\n")
    )


def parse_table_strings(body: str) -> list[str]:
    return [parse_lua_string(m) for m in re.findall(r'"((?:\\.|[^"\\])*)"', body)]


def parse_feat_file(path: Path) -> dict | None:
    text = path.read_text(encoding="utf-8-sig")
    data: dict = {
        "name": path.stem.removeprefix("sh_"),
        "description": "",
        "kind": "",
        "class": None,
        "traits": [],
        "level": 1,
        "path": path,
    }

    for m in RE_STRING.finditer(text):
        key = m.group("key")
        if key in ("name", "description", "kind", "class"):
            data[key] = parse_lua_string(m.group("val"))

    for m in RE_NUMBER.finditer(text):
        if m.group("key") == "level":
            try:
                data["level"] = int(float(m.group("val")))
            except ValueError:
                data["level"] = 1

    for m in RE_TABLE.finditer(text):
        if m.group("key") == "traits":
            data["traits"] = parse_table_strings(m.group("body"))

    return data


def relative_folder_parts(path: Path) -> tuple[str, str]:
    """Return (folder, subfolder) under feats/. Subfolder is '' if none."""
    rel = path.relative_to(FEATS_ROOT)
    parts = rel.parts
    # feats/<folder>/sh_*.lua  or  feats/<folder>/<sub>/sh_*.lua
    folder = parts[0] if len(parts) >= 2 else ""
    subfolder = parts[1] if len(parts) >= 3 else ""
    return folder, subfolder


def format_entry(feat: dict) -> str:
    traits = ", ".join(feat["traits"]) if feat["traits"] else "(none)"
    lines = [
        f"Name: {feat['name']}",
        f"Description: {feat['description']}",
        f"Kind: {feat['kind'] or '(unset)'}",
    ]
    if feat.get("class"):
        lines.append(f"Class: {feat['class']}")
    lines.append(f"Traits: {traits}")
    lines.append(f"Level: {feat['level']}")
    return "\n".join(lines)


def main() -> None:
    if not FEATS_ROOT.is_dir():
        raise SystemExit(f"Feats root not found: {FEATS_ROOT}")

    feats: list[dict] = []
    for path in FEATS_ROOT.rglob("sh_*.lua"):
        feat = parse_feat_file(path)
        if not feat:
            continue
        folder, subfolder = relative_folder_parts(path)
        feat["folder"] = folder
        feat["subfolder"] = subfolder
        feats.append(feat)

    feats.sort(
        key=lambda f: (
            f["folder"].lower(),
            f["subfolder"].lower(),
            int(f["level"]),
            f["name"].lower(),
        )
    )

    blocks: list[str] = []
    blocks.append("Feat Catalog")
    blocks.append(f"Source: {FEATS_ROOT}")
    blocks.append(f"Total feats: {len(feats)}")
    blocks.append("")

    current_section: tuple[str, str] | None = None
    for feat in feats:
        section = (feat["folder"], feat["subfolder"])
        if section != current_section:
            current_section = section
            folder, sub = section
            header = folder
            if sub:
                header = f"{folder}/{sub}"
            blocks.append("=" * 72)
            blocks.append(header.upper())
            blocks.append("=" * 72)
            blocks.append("")

        blocks.append(format_entry(feat))
        blocks.append("-" * 40)
        blocks.append("")

    OUT_PATH.write_text("\n".join(blocks).rstrip() + "\n", encoding="utf-8")
    print(f"Wrote {len(feats)} feats -> {OUT_PATH}")


if __name__ == "__main__":
    main()
