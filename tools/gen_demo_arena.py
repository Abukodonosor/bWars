#!/usr/bin/env python3
"""Generate maps/demo_arena.json, the small map used by Demo / Sandbox mode and the demo tour.

Usage:
    python3 tools/gen_demo_arena.py [--seed N] [--out PATH]

Deterministic: the same seed always writes the same file, so the map can be regenerated after a
format change and diffed. Layout (world units, cell_size 2):

    west base (player 0)  | open field | river with two leaf bridges | open field | east base (player 1)

The open ground on either side of the river is where sandbox fights happen; the two neutral camps
sit by the bridges so the tour and the sandbox have creeps to fight. Check the result with
python3 tools/validate_maps.py.
"""

from __future__ import annotations

import argparse
import math
import random
from pathlib import Path

from map_json import dumps

REPO = Path(__file__).resolve().parent.parent
W, H = 56, 40  # cells
CELL = 2.0
SEED = 20261126

TERRAIN_TYPES = [
    {"id": "ground", "name": "Ground", "color": "#6b8a3a", "pathing": ["ground", "air"], "speed": 1.0,
     "buildable": True, "diggable": True},
    {"id": "dirt", "name": "Dirt", "color": "#8a6a43", "pathing": ["ground", "air"], "speed": 1.0,
     "buildable": True, "diggable": True},
    {"id": "leaves", "name": "Leaf litter", "color": "#a8732a", "pathing": ["ground", "air"], "speed": 0.8,
     "buildable": False, "diggable": True},
    {"id": "moss", "name": "Moss", "color": "#4f7a35", "pathing": ["ground", "air"], "speed": 0.9,
     "buildable": True, "diggable": True},
    {"id": "sand", "name": "Sand", "color": "#c9b27a", "pathing": ["ground", "air"], "speed": 0.85,
     "buildable": True, "diggable": True},
    {"id": "water", "name": "Water", "color": "#3f6f9a", "pathing": ["air"], "speed": 1.0,
     "buildable": False, "diggable": False},
]
GROUND, DIRT, LEAVES, MOSS, SAND, WATER = range(6)

RIVER_X = (27, 29)  # water cells, inclusive
BRIDGES = [(8, 10), (29, 31)]  # bridge rows, inclusive
STARTS = [(16.0, 40.0), (96.0, 40.0)]
EXPANSIONS = [(40.0, 64.0), (72.0, 16.0)]  # contested mineral + food patches
SITE_RADIUS = 7.0


def build(seed: int) -> dict:
    rng = random.Random(seed)
    grid = [[GROUND] * W for _ in range(H)]
    # Base pads (dirt) and moss patches for some colour.
    for (sx, sy) in STARTS:
        cx, cy = int(sx / CELL), int(sy / CELL)
        for y in range(H):
            for x in range(W):
                if (x - cx) ** 2 + (y - cy) ** 2 <= 36:
                    grid[y][x] = DIRT
    for _ in range(6):
        mx, my, r = rng.randrange(10, W - 10), rng.randrange(3, H - 3), rng.randrange(2, 4)
        for y in range(max(0, my - r), min(H, my + r + 1)):
            for x in range(max(0, mx - r), min(W, mx + r + 1)):
                if grid[y][x] == GROUND and (x - mx) ** 2 + (y - my) ** 2 <= r * r:
                    grid[y][x] = MOSS
    # River (with sandy banks) and leaf bridges.
    for y in range(H):
        on_bridge = any(a <= y <= b for a, b in BRIDGES)
        for x in range(RIVER_X[0] - 1, RIVER_X[1] + 2):
            if RIVER_X[0] <= x <= RIVER_X[1]:
                grid[y][x] = LEAVES if on_bridge else WATER
            elif not on_bridge:
                grid[y][x] = SAND
    # Heights: a gentle swell, the river bed sunk below the banks.
    heights = []
    for vy in range(H + 1):
        row = []
        for vx in range(W + 1):
            h = int(round(3 * math.sin(vx * 0.21 + seed % 7) * math.cos(vy * 0.17)))
            in_river = RIVER_X[0] <= vx <= RIVER_X[1] + 1
            on_bridge = any(a <= vy <= b + 1 for a, b in BRIDGES)
            if in_river and not on_bridge:
                h = -6
            row.append(h)
        heights.append(row)

    next_id = iter(range(1, 10_000))
    resources = []
    for (sx, sy), side in zip(STARTS, (1, -1)):
        # Food behind the base, minerals above and below it.
        for dx, dy, kind, amount in [(-10, -6, "food", 3000), (-11, 3, "food", 3000),
                                     (2, -11, "minerals", 2500), (2, 11, "minerals", 2500)]:
            resources.append({"id": next(next_id), "resource": kind, "amount": amount,
                              "x": sx + dx * side, "y": sy + dy})
    # A contested expansion in each open field (minerals and food); the demo tour and the sandbox
    # site selector use them (colony anchors such as ant_feeder only go inside a site ring).
    for (sx, sy), side in zip(EXPANSIONS, (1, -1)):
        resources.append({"id": next(next_id), "resource": "minerals", "amount": 2000, "x": sx, "y": sy})
        resources.append({"id": next(next_id), "resource": "food", "amount": 2000, "x": sx - 5.0 * side, "y": sy + 4.0 * side})

    camps, units = [], []
    for name, cx, cy, level, members in [
        ("Widow nest", 44.0, 12.0, 2, ["spider_widow", "spider_hatchling", "spider_hatchling"]),
        ("Stray soldiers", 68.0, 68.0, 1, ["ant_soldier", "ant_soldier"]),
    ]:
        camp_id = next(next_id)
        camps.append({"id": camp_id, "name": name, "x": cx, "y": cy, "guard_radius": 6.0, "level": level})
        for i, unit in enumerate(members):
            a = 2 * math.pi * i / len(members)
            units.append({"id": next(next_id), "unit": unit, "owner": -1,
                          "x": round(cx + 2.4 * math.cos(a), 1), "y": round(cy + 2.4 * math.sin(a), 1),
                          "facing": round(math.degrees(a) % 360, 1), "camp": camp_id})

    doodads = []
    for _ in range(24):
        x, y = rng.uniform(4, W * CELL - 4), rng.uniform(4, H * CELL - 4)
        if grid[int(y / CELL)][int(x / CELL)] in (WATER, LEAVES, DIRT):
            continue
        doodads.append({"id": next(next_id), "doodad": rng.choice(["clover", "pebble", "acorn"]),
                        "x": round(x, 1), "y": round(y, 1), "facing": float(rng.randrange(0, 360, 15)),
                        "scale": round(rng.uniform(0.6, 1.3), 1)})

    return {
        "format": 1,
        "id": "demo_arena",
        "name": "Demo Arena",
        "description": "Small sandbox arena: two bases, a river with two leaf bridges, two creep camps and open "
                       "ground for test fights. Used by Demo / Sandbox mode and the demo tour.",
        "author": "Bug Wars team (tools/gen_demo_arena.py, seed %d)" % seed,
        "players": 2,
        "width": W,
        "height": H,
        "cell_size": CELL,
        "height_scale": 0.1,
        "terrain_types": TERRAIN_TYPES,
        "terrain": ["".join("0123456789abcdefghijklmnopqrstuvwxyz"[c] for c in row) for row in grid],
        "heights": heights,
        "start_locations": [{"player": 0, "x": STARTS[0][0], "y": STARTS[0][1]},
                            {"player": 1, "x": STARTS[1][0], "y": STARTS[1][1]}],
        "resources": resources,
        "buildings": [],
        "units": units,
        "creep_camps": camps,
        "doodads": doodads,
        "regions": [{"id": next(next_id), "name": "arena", "x": 32.0, "y": 8.0, "w": 48.0, "h": 64.0}],
        "expansion_sites": [{"id": next(next_id), "x": x, "y": y, "radius": 9.0, "layout": "main", "richness": "main",
                             "player": i} for i, (x, y) in enumerate(STARTS)]
        + [{"id": next(next_id), "x": x - 2.5 * side, "y": y + 2.0 * side, "radius": SITE_RADIUS, "layout": "natural",
            "richness": "natural"} for (x, y), side in zip(EXPANSIONS, (1, -1))],
        "triggers": [],
    }


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--seed", type=int, default=SEED)
    ap.add_argument("--out", type=Path, default=REPO / "maps" / "demo_arena.json")
    args = ap.parse_args()
    doc = build(args.seed)
    args.out.write_text(dumps(doc), encoding="utf-8")
    print(f"wrote {args.out} (seed {args.seed})")


if __name__ == "__main__":
    main()
