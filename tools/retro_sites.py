#!/usr/bin/env python3
"""Expansion sites for the older two-player meadows (Twin Hollows, Grand Meadow).

Usage:
    python3 tools/retro_sites.py [--check]

Their resources stay as they were; this only marks each base location as an expansion site
(docs/MAPS.md), authored for player 0 and mirrored through the map centre like the maps
themselves. Mains get a wide ring because their nodes sit far from the hall. Writes
maps/twin_hollows.json in place; tools/gen_grand_meadow.py calls with_sites() itself, so its
--check stays exact. --check exits 1 if twin_hollows.json is stale.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from map_json import dumps  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
# map id -> [(x, y, radius, layout)] for player 0 (world units); sites[0] is the main.
# Twin Hollows is mirrored on its anti-diagonal (mains) and its diagonal (corner patches), so it
# lists both sides: (x, y, radius, layout, player or None).
FULL = {
    "twin_hollows": [(24.0, 24.0, 14.0, "main", 0), (102.0, 102.0, 14.0, "main", 1),
                     (110.0, 42.0, 9.0, "rich", None), (42.0, 110.0, 9.0, "rich", None)],
}
SITES = {
    "grand_meadow": [(36.0, 36.0, 18.0, "main"), (40.0, 94.0, 10.0, "natural"), (104.0, 34.0, 10.0, "standard"),
                     (168.0, 30.0, 10.0, "rich"), (104.0, 106.0, 10.0, "gold")],
}
RICHNESS = {"main": "main", "natural": "natural", "standard": "standard", "rich": "rich", "gold": "gold"}


def with_sites(doc: dict) -> dict:
    """doc with expansion_sites (ids after every other object), keys in the editor's order."""
    size = (doc["width"] * doc.get("cell_size", 2.0), doc["height"] * doc.get("cell_size", 2.0))
    used = [o["id"] for k in ("resources", "buildings", "units", "creep_camps", "doodads", "regions") for o in doc.get(k, [])]
    oid = max(used, default=0) + 1
    sites = []
    for x, y, r, lay, player in FULL.get(doc["id"], []):
        sites.append({"id": oid, "x": x, "y": y, "radius": r, "layout": lay, "richness": RICHNESS[lay]})
        if player is not None:
            sites[-1]["player"] = player
        oid += 1
    for side in (0, 1) if doc["id"] in SITES else ():
        for k, (x, y, r, lay) in enumerate(SITES[doc["id"]]):
            px, py = (x, y) if side == 0 else (size[0] - x, size[1] - y)
            s = {"id": oid, "x": px, "y": py, "radius": r, "layout": lay, "richness": RICHNESS[lay]}
            if k == 0:
                s["player"] = side
            sites.append(s)
            oid += 1
    out = {k: v for k, v in doc.items() if k not in ("expansion_sites", "triggers")}
    out["expansion_sites"] = sites
    out["triggers"] = doc.get("triggers", [])
    return out


def main() -> int:
    path = REPO_ROOT / "maps" / "twin_hollows.json"
    text = dumps(with_sites(json.loads(path.read_text(encoding="utf-8"))))
    if "--check" in sys.argv:
        stale = path.read_text(encoding="utf-8") != text
        print("stale: maps/twin_hollows.json" if stale else "up to date")
        return 1 if stale else 0
    path.write_text(text, encoding="utf-8")
    print("wrote maps/twin_hollows.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
