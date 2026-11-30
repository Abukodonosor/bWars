#!/usr/bin/env python3
"""Generate the Bug Wars icon set from code (no external art).

Usage:
    python3 tools/icons/generate.py [--data DIR] [--out DIR] [--sheet FILE] [--check]

Writes, under client/assets/icons/:
    <kind>/<id>.svg            128x128 icon (normal state)
    <kind>/<state>/<id>.svg    hover, pressed, disabled, locked variants
    minimap/<id>.svg           32x32 flat faction-coloured silhouette (units, buildings, heroes)
    manifest.json              id -> kind, files, name (read by client/scripts/ui/icon_library.gd)
and docs/icons_sheet.html, a contact sheet to review the set in a browser.

SVG on purpose: vector, so the game rasterises each icon at the exact
button size (crisp at 32 px and at 128 px), diffs stay readable, and the
output is byte-for-byte reproducible. Stdlib only.

--check regenerates into memory and exits 1 if any file on disk differs
(use in CI to catch a forgotten regeneration)."""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import catalog  # noqa: E402
import glyphs_buildings  # noqa: E402,F401  (registers glyphs)
import glyphs_race_buildings  # noqa: E402,F401  (registers glyphs)
import glyphs_food  # noqa: E402,F401  (registers glyphs)
import glyphs_creatures  # noqa: E402,F401
import glyphs_symbols  # noqa: E402,F401
import glyphs_marked  # noqa: E402,F401
import glyphs_orders  # noqa: E402,F401
import style  # noqa: E402
from glyphs_common import GLYPHS  # noqa: E402
from svg import Doc, Painter  # noqa: E402

REPO = HERE.parent.parent
KINDS = ("units", "buildings", "heroes", "abilities", "mutations", "orders", "resources", "buffs", "ui")
# Which state variants each kind ships (buffs and resources are never buttons).
STATES_FOR = {
    "units": style.STATES, "buildings": style.STATES, "heroes": style.STATES, "abilities": style.STATES,
    "mutations": style.STATES, "orders": ("normal", "hover", "pressed", "disabled"), "ui": ("normal", "hover",
                                                                                          "pressed", "disabled"),
    "resources": ("normal",), "buffs": ("normal",),
}
MINIMAP_SIZE = 32


class DuplicateGlyph(Exception):
    pass


def check_distinct(specs: list[catalog.Spec]) -> None:
    """No two icons may share a glyph function + parameters (same silhouette)."""
    seen: dict[tuple, str] = {}
    for s in specs:
        if s.glyph not in GLYPHS:
            raise KeyError(f"{s.kind}/{s.id}: unknown glyph {s.glyph}")
        prev = seen.get(s.signature)
        if prev:
            raise DuplicateGlyph(f"{s.kind}/{s.id} draws the same glyph as {prev}: {s.signature}")
        seen[s.signature] = f"{s.kind}/{s.id}"
    ids: dict[str, str] = {}
    for s in specs:
        if s.id in ids:
            raise DuplicateGlyph(f"id {s.id} is listed twice ({ids[s.id]} and {s.kind})")
        ids[s.id] = s.kind


def _bg_category(s: catalog.Spec) -> str:
    if s.kind == "buffs":
        return "buffs_good" if s.school == "good" else "buffs_bad"
    return s.kind


def _draw_glyph(doc: Doc, s: catalog.Spec, mode: str, accent: str) -> list[str]:
    pal = style.palette(s.creature, accent)
    p = Painter(doc, pal, mode, flat_color=accent)
    GLYPHS[s.glyph](p, **dict(s.params))
    return p.out


def render_icon(s: catalog.Spec) -> str:
    doc = Doc()
    accent = style.FACTIONS.get(s.faction, style.FACTIONS["none"])
    hero = s.kind == "heroes"
    if s.kind == "buffs":
        bg = style.BACKGROUNDS[_bg_category(s)]
    else:
        bg = style.bg_colors(s.kind, s.school, s.faction)
    out: list[str] = []
    clip = style.frame_under(doc, out, s.kind, bg, accent, hero)
    out.append(f'<g clip-path="{clip}">')
    # Drop shadow: the glyph in black, offset down-right, half transparent.
    out.append('<g transform="translate(2.5 3.5)" opacity="0.5">')
    out.extend(_draw_glyph(doc, s, "shadow", accent))
    out.append("</g>")
    out.extend(_draw_glyph(doc, s, "full", accent))
    out.append("</g>")
    style.frame_over(doc, out, s.kind, hero)
    return doc.render(out, style.SIZE)


def render_minimap(s: catalog.Spec) -> str:
    """Flat faction-coloured silhouette with a dark outline, no frame."""
    doc = Doc()
    accent = style.FACTIONS.get(s.faction, style.FACTIONS["none"])
    body = _draw_glyph(doc, s, "flat", accent)
    return doc.render(body, MINIMAP_SIZE)


def build_files(data: Path) -> tuple[dict[str, str], dict]:
    """All output files (relative path -> text) and the manifest."""
    specs = catalog.build(data)
    check_distinct(specs)
    files: dict[str, str] = {}
    icons: dict[str, dict] = {}
    for s in specs:
        normal = render_icon(s)
        entry = {"kind": s.kind, "name": s.name, "file": f"{s.kind}/{s.id}.svg", "states": {}}
        files[entry["file"]] = normal
        # Default icons ship the normal state only; the client derives the rest.
        for st in () if s.default else STATES_FOR[s.kind]:
            if st == "normal":
                continue
            rel = f"{s.kind}/{st}/{s.id}.svg"
            files[rel] = style.apply_state(normal, st)
            entry["states"][st] = rel
        if s.minimap:
            rel = f"minimap/{s.id}.svg"
            files[rel] = render_minimap(s)
            entry["minimap"] = rel
        if s.kind == "abilities":
            entry["school"] = s.school
        if s.kind == "buffs":
            entry["harmful"] = s.school == "bad"
        icons[s.id] = entry
    manifest = {
        "version": 1,
        "generator": "tools/icons/generate.py",
        "size": style.SIZE,
        "minimap_size": MINIMAP_SIZE,
        "states": list(style.STATES),
        "kinds": list(KINDS),
        "icons": dict(sorted(icons.items())),
    }
    files["manifest.json"] = json.dumps(manifest, indent=1, sort_keys=False) + "\n"
    # Two different ids never share a file, and never share a picture.
    by_hash: dict[str, str] = {}
    for s in specs:
        h = hashlib.sha256(files[f"{s.kind}/{s.id}.svg"].encode()).hexdigest()
        if h in by_hash:
            raise DuplicateGlyph(f"{s.id} and {by_hash[h]} render identical icons")
        by_hash[h] = s.id
    return files, manifest


def contact_sheet(manifest: dict, icons_rel: str) -> str:
    """docs/icons_sheet.html: every icon, its states and minimap, by kind."""
    rows = []
    for kind in KINDS:
        items = [(i, e) for i, e in manifest["icons"].items() if e["kind"] == kind]
        if not items:
            continue
        cards = []
        for iid, e in items:
            states = "".join(
                f'<img class="st" src="{icons_rel}/{html.escape(e["states"][st])}" title="{st}" alt="{st}">'
                for st in ("hover", "pressed", "disabled", "locked") if st in e["states"])
            mini = (f'<img class="mm" src="{icons_rel}/{html.escape(e["minimap"])}" title="minimap" alt="minimap">'
                    if "minimap" in e else "")
            extra = f' · {e["school"]}' if "school" in e else ""
            cards.append(
                f'<figure><img class="main" src="{icons_rel}/{html.escape(e["file"])}" alt="{html.escape(iid)}">'
                f'<div class="row">{states}{mini}</div>'
                f'<figcaption><b>{html.escape(e["name"] or iid)}</b><br><code>{html.escape(iid)}</code>'
                f'{html.escape(extra)}</figcaption></figure>')
        rows.append(f'<section><h2>{kind} <small>({len(items)})</small></h2><div class="grid">{"".join(cards)}</div>'
                    f'</section>')
    sizes = "".join(f'<img src="{icons_rel}/{html.escape(manifest["icons"][i]["file"])}" width="{w}" height="{w}">'
                    for i in ("ant_soldier", "spider_widow", "hero_queen_ant", "queen_formic_spray")
                    if i in manifest["icons"] for w in (32, 48, 64, 128))
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Bug Wars icons</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
body {{ background:#14110d; color:#e9dcc0; font:14px/1.4 system-ui, sans-serif; margin:24px; }}
h1 {{ color:#f2c66a; margin:0 0 4px; }} h2 {{ color:#e8a33a; border-bottom:1px solid #3a2e1e; padding-bottom:4px; }}
small, figcaption code {{ color:#9a8a6a; }}
.grid {{ display:grid; grid-template-columns:repeat(auto-fill, minmax(190px, 1fr)); gap:14px; }}
figure {{ margin:0; background:#1e1912; border:1px solid #3a2e1e; border-radius:8px; padding:10px; }}
img.main {{ width:128px; height:128px; display:block; margin:0 auto 6px; }}
.row {{ display:flex; gap:4px; justify-content:center; align-items:center; min-height:34px; }}
img.st {{ width:34px; height:34px; }} img.mm {{ width:32px; height:32px; background:#3a4a2a; border-radius:4px; margin-left:6px; }}
figcaption {{ font-size:12px; text-align:center; margin-top:6px; }}
.sizes img {{ margin-right:8px; vertical-align:bottom; }}
</style></head><body>
<h1>Bug Wars icon set</h1>
<p>Generated by <code>tools/icons/generate.py</code> ({len(manifest["icons"])} icons). Under each icon:
hover, pressed, disabled, locked, and the 32&nbsp;px minimap mark on a grass swatch.</p>
<div class="sizes"><h2>At game sizes (32, 48, 64, 128 px)</h2>{sizes}</div>
{"".join(rows)}
</body></html>
"""


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--data", type=Path, default=REPO / "data")
    ap.add_argument("--out", type=Path, default=REPO / "client" / "assets" / "icons")
    ap.add_argument("--sheet", type=Path, default=REPO / "docs" / "icons_sheet.html")
    ap.add_argument("--check", action="store_true", help="fail if files on disk are stale")
    args = ap.parse_args(argv)
    try:
        files, manifest = build_files(args.data)
    except (catalog.MissingIcon, DuplicateGlyph, KeyError) as e:
        print(f"icons: {e}", file=sys.stderr)
        return 1
    rel = os.path.relpath(args.out.resolve(), args.sheet.resolve().parent)
    sheet = contact_sheet(manifest, Path(rel).as_posix())
    if args.check:
        stale = [p for p, text in files.items() if not (args.out / p).exists() or (args.out / p).read_text() != text]
        known = set(files)
        extra = [p.relative_to(args.out).as_posix() for p in args.out.rglob("*.svg")
                 if p.relative_to(args.out).as_posix() not in known]
        if not args.sheet.exists() or args.sheet.read_text() != sheet:
            stale.append(str(args.sheet))
        if stale or extra:
            print(f"icons: {len(stale)} stale, {len(extra)} orphaned files; run python3 tools/icons/generate.py",
                  file=sys.stderr)
            for p in (stale + extra)[:20]:
                print("  " + p, file=sys.stderr)
            return 1
        print(f"icons: {len(manifest['icons'])} icons up to date")
        return 0
    # Remove SVGs that no longer belong to the set (renamed or deleted ids).
    if args.out.exists():
        for p in args.out.rglob("*.svg"):
            if p.relative_to(args.out).as_posix() not in files:
                p.unlink()
                imp = p.with_name(p.name + ".import")
                if imp.exists():
                    imp.unlink()
    for relp, text in files.items():
        path = args.out / relp
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists() or path.read_text() != text:
            path.write_text(text)
    args.sheet.parent.mkdir(parents=True, exist_ok=True)
    args.sheet.write_text(sheet)
    print(f"icons: {len(manifest['icons'])} icons, {len(files)} files -> {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
