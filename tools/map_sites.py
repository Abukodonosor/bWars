"""Expansion site checks for tools/validate_maps.py (docs/MAPS.md, schema expansion_sites).

- every layout id exists in data/maps/site_layouts.json
- with sites, each start has exactly one main site (player = its slot) on its start location
- sites do not overlap, and no blocking doodad stands in a colony ring
- fairness: resources go to the nearest site within its radius + 8; every site of one layout
  holds the same total of each resource, so the totals per player are symmetric
"""

from __future__ import annotations

import json
import math

from map_reach import circles
from pathlib import Path

LAYOUTS = Path(__file__).resolve().parent.parent / "data" / "maps" / "site_layouts.json"
PATCH = 8.0


def _layout_ids() -> set:
    try:
        return {lay["id"] for lay in json.loads(LAYOUTS.read_text(encoding="utf-8"))["layouts"]}
    except (OSError, ValueError, KeyError):
        return set()


def site_errors(doc: dict) -> list[str]:
    sites = doc.get("expansion_sites", [])
    if not sites:
        return []
    errors = []
    known = _layout_ids()
    for i, s in enumerate(sites):
        if s["layout"] not in known:
            errors.append(f"$.expansion_sites[{i}]: unknown layout {s['layout']!r} (data/maps/site_layouts.json)")
        for j in range(i):
            o = sites[j]
            if math.dist((s["x"], s["y"]), (o["x"], o["y"])) < s["radius"] + o["radius"]:
                errors.append(f"$.expansion_sites[{i}]: overlaps site {o['id']}")
        for d in doc.get("doodads", []):
            if d.get("blocking") and any(math.dist((s["x"], s["y"]), (cx, cy)) < s["radius"]
                                         for cx, cy, _r in circles(d)):
                errors.append(f"$.expansion_sites[{i}]: blocking doodad {d['id']} inside the colony ring")
    for st in doc.get("start_locations", []):
        mains = [s for s in sites if s.get("player") == st["player"]]
        if len(mains) != 1:
            errors.append(f"$.expansion_sites: player {st['player']} needs exactly one main site, has {len(mains)}")
        elif math.dist((mains[0]["x"], mains[0]["y"]), (st["x"], st["y"])) > 4.0:
            errors.append(f"$.expansion_sites: player {st['player']}'s main site is not on the start location")
    totals: dict[int, dict[str, int]] = {s["id"]: {} for s in sites}
    for r in doc.get("resources", []):
        best = min(sites, key=lambda s: math.dist((s["x"], s["y"]), (r["x"], r["y"])))
        if math.dist((best["x"], best["y"]), (r["x"], r["y"])) <= best["radius"] + PATCH:
            t = totals[best["id"]]
            t[r["resource"]] = t.get(r["resource"], 0) + r["amount"]
    by_layout: dict[str, dict] = {}
    for s in sites:
        ref = by_layout.setdefault(s["layout"], totals[s["id"]])
        if totals[s["id"]] != ref:
            errors.append(f"site {s['id']} ({s['layout']}): resources {totals[s['id']]} differ from other "
                          f"{s['layout']} sites {ref}")
    return errors
