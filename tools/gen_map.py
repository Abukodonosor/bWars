#!/usr/bin/env python3
"""Generate the multi-player skirmish maps (rotationally symmetric N-start meadows).

Usage:
    python3 tools/gen_map.py [--check]

Writes maps/four_corners.json (4 starts), maps/six_clearing.json (6) and maps/eight_ring.json (8). Every base is
the same layout rotated about the map centre, so the maps are fair for any slot. Each base has
two food and two mineral patches like Twin Hollows; each also owns a rich mineral patch on the contested centre ring.
Creep camps are off (an empty list); add them later in the editor if wanted.

Deterministic (no randomness beyond a fixed seed), stdlib only. --check regenerates in memory
and exits 1 if a file on disk differs. Validate with tools/validate_maps.py.
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from map_json import dumps  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
TERRAIN_TYPES = [
    {"id": "ground", "name": "Ground", "color": "#6b8a3a", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": True},
    {"id": "dirt", "name": "Dirt", "color": "#8a6a43", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": True},
    {"id": "moss", "name": "Moss", "color": "#4f7a35", "pathing": ["ground", "air"], "speed": 0.9, "buildable": True, "diggable": True},
    {"id": "rock", "name": "Rock", "color": "#7d7a76", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": False},
]
T = {t["id"]: i for i, t in enumerate(TERRAIN_TYPES)}

# Base layout relative to the start, in a frame where "out" points from the centre to the start
# (x: along out, y: sideways). Same offsets as Twin Hollows' main (about 13-16 units away).
BASE_RESOURCES = [("food", 2000, 2.0, -14.0), ("food", 2000, 8.0, -12.0),
                  ("minerals", 1500, 2.0, 14.0), ("minerals", 1500, 8.0, 12.0)]
# One contested rich mineral patch per base, on the centre ring toward that base (radius 9), so
# the middle stays symmetric for any player count.
CENTRE_RING = 9.0
DOODADS = ["pebble", "clover", "grass_tuft", "mushroom", "twig", "dry_leaf"]

MAPS = [
    {"id": "four_corners", "name": "Four Corners", "players": 4, "cells": 96, "radius": 0.36, "angle0": 225.0,
     "description": "Four hollows around a mossy middle. Two-versus-two or a four-way brawl."},
    {"id": "six_clearing", "name": "Six Clearing", "players": 6, "cells": 112, "radius": 0.38, "angle0": 270.0,
     "description": "Six bases ringed around a rock clearing. Three-versus-three or free-for-all."},
    {"id": "eight_ring", "name": "Eight Ring", "players": 8, "cells": 128, "radius": 0.40, "angle0": 247.5,
     "description": "Eight bases on a ring around shared rich patches. Four-versus-four or an eight-way war."},
]


def build(spec: dict) -> dict:
    n, cells, cs = spec["players"], spec["cells"], 2.0
    size = cells * cs
    c = size / 2
    r = size * spec["radius"]
    starts = []
    for i in range(n):
        a = math.radians(spec["angle0"] + 360.0 * i / n)
        starts.append((round(c + r * math.cos(a), 1), round(c + r * math.sin(a), 1), a))
    terrain = [[T["ground"]] * cells for _ in range(cells)]
    heights = [[0] * (cells + 1) for _ in range(cells + 1)]
    for y in range(cells):
        for x in range(cells):
            px, py = (x + 0.5) * cs, (y + 0.5) * cs
            dc = math.hypot(px - c, py - c)
            ds = min(math.hypot(px - s[0], py - s[1]) for s in starts)
            if ds < 10.0:
                terrain[y][x] = T["dirt"]
            elif dc < 10.0:
                terrain[y][x] = T["rock" if n >= 6 else "moss"]
            elif dc < 18.0:
                terrain[y][x] = T["moss"]
    # Each base sits on a gentle plateau; the heights are a function of the distance to the nearest
    # start, so the symmetry carries over.
    for y in range(cells + 1):
        for x in range(cells + 1):
            ds = min(math.hypot(x * cs - s[0], y * cs - s[1]) for s in starts)
            heights[y][x] = max(0, round(8 * (1 - ds / 26.0))) if ds < 26.0 else 0
    oid = 1
    resources, doodads = [], []

    def place(ox: float, oy: float, a: float) -> tuple[float, float]:
        return ox * math.cos(a) - oy * math.sin(a), ox * math.sin(a) + oy * math.cos(a)

    for sx, sy, a in starts:
        for res, amount, ox, oy in BASE_RESOURCES:
            dx, dy = place(ox, oy, a)
            resources.append({"id": oid, "resource": res, "amount": amount,
                              "x": round(sx + dx, 1), "y": round(sy + dy, 1)})
            oid += 1
    for _sx, _sy, a in starts:
        resources.append({"id": oid, "resource": "minerals", "amount": 2500,
                          "x": round(c + CENTRE_RING * math.cos(a), 1), "y": round(c + CENTRE_RING * math.sin(a), 1)})
        oid += 1
    rng = random.Random(4242)
    # One rotated set of doodads per base wedge (decoration only, nothing blocks).
    wedge = []
    for _ in range(6):
        wedge.append((rng.uniform(-r * 0.5, r * 0.2), rng.uniform(-20, 20), rng.choice(DOODADS),
                      rng.choice([0.8, 1.0, 1.2])))
    for sx, sy, a in starts:
        for ox, oy, kind, scale in wedge:
            dx, dy = place(ox - 18.0, oy, a)
            x, y = round(sx + dx, 1), round(sy + dy, 1)
            if 1 < x < size - 1 and 1 < y < size - 1:
                doodads.append({"id": oid, "doodad": kind, "x": x, "y": y, "facing": 0.0, "scale": scale})
                oid += 1
    return {
        "format": 1, "id": spec["id"], "name": spec["name"], "description": spec["description"],
        "author": "Bug Wars team", "players": n, "width": cells, "height": cells, "cell_size": cs,
        "height_scale": 0.1, "terrain_types": TERRAIN_TYPES,
        "terrain": ["".join(B36[v] for v in row) for row in terrain],
        "heights": heights,
        # Team hint: the two halves of the ring (the lobby's "Balance" default).
        "start_locations": [{"player": i, "x": s[0], "y": s[1], "team": 1 + (2 * i) // n}
                            for i, s in enumerate(starts)],
        "resources": resources, "buildings": [], "units": [], "creep_camps": [], "doodads": doodads,
        "regions": [{"id": oid, "name": "center", "x": c - 12, "y": c - 12, "w": 24.0, "h": 24.0}],
        "triggers": [],
    }


def check_symmetry(doc: dict) -> None:
    """Every start sees the same resource distances (fair by construction)."""
    profile = None
    for s in doc["start_locations"]:
        d = sorted(math.hypot(r["x"] - s["x"], r["y"] - s["y"]) for r in doc["resources"])
        ok = profile is None or all(abs(a - b) < 0.3 for a, b in zip(d, profile))
        assert ok, f"{doc['id']}: asymmetric resources at start {s['player']}"
        profile = d


def render(doc: dict) -> str:
    """The editor's map layout, so an unchanged save in the editor is byte-identical."""
    return dumps(doc)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true", help="exit 1 if a map on disk is out of date")
    args = ap.parse_args()
    stale = 0
    for spec in MAPS:
        doc = build(spec)
        check_symmetry(doc)
        path = REPO_ROOT / "maps" / f"{spec['id']}.json"
        text = render(doc)
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != text:
                print(f"stale: {path.relative_to(REPO_ROOT)}")
                stale += 1
        else:
            path.write_text(text, encoding="utf-8")
            print(f"wrote {path.relative_to(REPO_ROOT)} ({spec['players']} starts)")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
