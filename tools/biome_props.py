"""Prop clusters for the biome maps (tools/gen_biome_map.py), driven by the client's prop table.

Sizes, footprints and tags come from client/scripts/props/prop_table.gd (tools/prop_table.py), so
the client draws exactly what the generator places. A map spec names cluster recipes and their
density ("props": {recipe: weight}); recipes are in biome_specs.RECIPES. A kind with "block" > 0 in
the table blocks pathing: written as "blocking" + "radius" (block x scale, world units), the same
fields sim/terrain_grid.gd already reads. Rules match expansion_props.py: nothing on cliffs or
bridges (water only for "water"-tagged kinds such as lily pads), nothing in site rings, node patches
or near a start, no blocker on a lane. Clusters are authored on one cell per symmetry orbit and
stamped by every symmetry, so props are as fair as the terrain.
"""

from __future__ import annotations

import math
import random

from cave_carve import _seg_dist
from expansion_field import BRIDGE, WALK, WATER
from expansion_props import LANE_HALF
from prop_table import props as load_props

TABLE = load_props()
SPREAD = 4.5   # cluster radius in cells
DENSITY = 0.0035


def place(g, spec: dict, sites: list, starts: list, lanes: list, rng_seed: int, cs: float) -> list:
    from biome_specs import RECIPES
    dens = spec.get("props", {})
    names = sorted(dens)
    out, blockers, seen = [], [], set()

    def ok(x: float, y: float, r: float, blocks: bool, wet: bool) -> bool:
        cx, cy = int(x), int(y)
        if not (2 <= cx < g.w - 2 and 2 <= cy < g.h - 2):
            return False
        for yy in (int(y - r), cy, int(y + r)):
            for xx in (int(x - r), cx, int(x + r)):
                v = g.get(xx, yy)
                if (v != WATER) if wet else (v not in WALK or v == BRIDGE):
                    return False
        if any(math.hypot(x - s["x"], y - s["y"]) < s["clear"] + r + 0.5 for s in sites):
            return False
        if any(math.hypot(x - p[0], y - p[1]) < 9 for p in starts):
            return False
        if blocks and any(_seg_dist(x, y, a, b) < LANE_HALF + r for a, b in lanes):
            return False
        return not any(math.hypot(x - bx, y - by) < r + br + 0.3 for bx, by, br in blockers)

    for cy in range(g.h):
        for cx in range(g.w):
            if not g.canonical(cx, cy):
                continue
            pick, acc, recipe = g.cell_noise(cx, cy, 21), 0.0, None
            for name in names:
                acc += dens[name] * DENSITY
                if pick < acc:
                    recipe = name
                    break
            if recipe is None:
                continue
            rng = random.Random(rng_seed * 1000003 + cy * 4099 + cx)
            members = []
            for kind, lo, hi in RECIPES[recipe]:
                for _ in range(rng.randint(lo, hi)):
                    a, d = rng.uniform(0, 2 * math.pi), rng.uniform(0, SPREAD) * (0.3 if not members else 1.0)
                    members.append((kind, cx + 0.5 + d * math.cos(a), cy + 0.5 + d * math.sin(a), rng.uniform(0, 359.9),
                                    rng.random()))
            for kind, x, y, facing, t in members:
                e = TABLE[kind]
                lo, hi = e["scale"]
                scale = round(lo + (hi - lo) * t, 2)
                block = float(e.get("block", 0))
                r = block * scale / cs
                wet = "water" in e.get("tags", [])
                copies = [g.apply(m, x, y) for m in g.g]
                if not all(ok(px, py, r, block > 0, wet) for px, py in copies):
                    continue
                uniq = {(round(px, 2), round(py, 2)) for px, py in copies}
                if block and len(uniq) > 1 and min(math.dist(a, b) for a in uniq for b in uniq if a != b) < 2 * r + 0.3:
                    continue
                for m, (px, py) in zip(g.g, copies):
                    k = (kind, round(px, 2), round(py, 2))
                    if k in seen:
                        continue
                    seen.add(k)
                    d = {"doodad": kind, "x": px, "y": py, "facing": g.turn(m, round(facing, 1)), "scale": scale}
                    if block:
                        d["blocking"] = True
                        d["radius"] = round(r * cs, 2)
                        blockers.append((px, py, r))
                        g.block(px, py, r)
                    out.append(d)
    return out
