"""Ambient props for the expansion maps (tools/gen_expansion_map.py): we are bugs, so the world is giant.

Props come in clusters by family (stones, mushrooms, plants, litter). Big boulders, giant mushroom
stems, root arches and fallen logs block pathing (doodad "blocking" + footprint "radius", turned into
blocked cells by sim/terrain_grid.gd); the rest is decoration drawn by client/scripts/props.
Rules: nothing on water, cliffs or bridges, nothing in a site's ring or node patch or near a start,
and no blocker on a lane (site-to-site corridors kept open for big units). Clusters are authored on
one cell per symmetry orbit and stamped by every symmetry, so the props are as fair as the terrain.
"""

from __future__ import annotations

import math
import random

from expansion_field import WALK, BRIDGE
from cave_carve import _seg_dist

# kind -> (blocking footprint radius range in world units or None, scale range)
KINDS = {
    "boulder_round": ((2.2, 4.0), None), "boulder_angular": ((2.0, 3.4), None),
    "stone_small": (None, (0.6, 1.3)), "pebble": (None, (0.8, 1.4)), "moss_patch": (None, (0.8, 1.6)),
    "mushroom_giant": ((1.0, 1.6), None), "mushroom_glow": ((1.0, 1.2), None), "mushroom_cluster": (None, (0.7, 1.3)),
    "grass_blade": (None, (0.8, 1.6)), "clover_leaf": (None, (0.8, 1.5)), "fern": (None, (0.8, 1.4)),
    "flower_big": (None, (0.8, 1.3)), "dandelion": (None, (0.8, 1.3)), "vine": (None, (0.8, 1.3)),
    "root_arch": ((1.3, 1.8), None),
    "twig_big": (None, (0.8, 1.4)), "log_fallen": ((1.6, 2.2), None), "leaf_fallen": (None, (0.8, 1.6)),
    "pebbles": (None, (0.8, 1.3)), "dew_drop": (None, (0.6, 1.2)), "petal": (None, (0.8, 1.3)),
}
# Base footprint radius of each blocking mesh at scale 1 (client/scripts/props), to derive scale.
BASE_R = {"boulder_round": 1.0, "boulder_angular": 1.0, "mushroom_giant": 0.5, "mushroom_glow": 0.4,
          "root_arch": 1.0, "log_fallen": 1.0}
# family -> [(kind, min count, max count)]; the first entry is the cluster's anchor.
FAMILIES = {
    "stones": [("boulder_round", 1, 1), ("boulder_angular", 0, 1), ("stone_small", 2, 4), ("moss_patch", 1, 2), ("pebble", 1, 3)],
    "mushrooms": [("mushroom_giant", 1, 3), ("mushroom_glow", 0, 2), ("mushroom_cluster", 2, 4), ("moss_patch", 0, 1)],
    "plants": [("grass_blade", 3, 7), ("fern", 1, 2), ("flower_big", 0, 2), ("dandelion", 0, 2), ("clover_leaf", 1, 3),
               ("vine", 0, 1), ("root_arch", 0, 1)],
    "litter": [("log_fallen", 0, 1), ("twig_big", 1, 2), ("leaf_fallen", 2, 4), ("pebbles", 1, 2), ("dew_drop", 1, 3),
               ("petal", 1, 3)],
}
SPREAD = {"stones": 5.0, "mushrooms": 4.5, "plants": 4.0, "litter": 4.5}   # cluster radius in cells
LANE_HALF = 4.0        # cells kept free of blockers either side of a lane


def lanes_for(sites: list, starts: list, centre, extra: list) -> list:
    """Segments kept open: each site to its two nearest sites and toward the map centre."""
    segs = [tuple(seg) for seg in extra]
    pts = [(s["x"], s["y"]) for s in sites]
    for i, p in enumerate(pts):
        near = sorted(range(len(pts)), key=lambda j: (math.dist(p, pts[j]), j))[1:3]
        segs += [(p, pts[j]) for j in near]
        segs.append((p, centre))
    return segs


def place(g, spec: dict, sites: list, starts: list, lanes: list, rng_seed: int, cs: float) -> list:
    dens = spec.get("props", {})
    out, blockers, seen = [], [], set()

    def ok(x: float, y: float, r: float, blocks: bool) -> bool:
        cx, cy = int(x), int(y)
        if not (2 <= cx < g.w - 2 and 2 <= cy < g.h - 2):
            return False
        for yy in (int(y - r), cy, int(y + r)):
            for xx in (int(x - r), cx, int(x + r)):
                if g.get(xx, yy) not in WALK or g.get(xx, yy) == BRIDGE:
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
            pick = g.cell_noise(cx, cy, 21)
            fam = None
            acc = 0.0
            for name in ("stones", "mushrooms", "plants", "litter"):
                acc += dens.get(name, 0.0) * 0.0035
                if pick < acc:
                    fam = name
                    break
            if fam is None:
                continue
            rng = random.Random(rng_seed * 1000003 + cy * 4099 + cx)
            members = []
            for kind, lo, hi in FAMILIES[fam]:
                for _ in range(rng.randint(lo, hi)):
                    a, d = rng.uniform(0, 2 * math.pi), rng.uniform(0, SPREAD[fam]) * (0.3 if not members else 1.0)
                    members.append((kind, cx + 0.5 + d * math.cos(a), cy + 0.5 + d * math.sin(a), rng.uniform(0, 359.9),
                                    rng.random()))
            for kind, x, y, facing, t in members:
                foot, scale_rng = KINDS[kind]
                r = (foot[0] + (foot[1] - foot[0]) * t) / cs if foot else 0.0
                copies = [g.apply(m, x, y) for m in g.g]
                if not all(ok(px, py, r, foot is not None) for px, py in copies):
                    continue
                uniq = {(round(px, 2), round(py, 2)) for px, py in copies}
                if foot and len(uniq) > 1 and min(math.hypot(a[0] - b[0], a[1] - b[1]) for a in uniq for b in uniq if a != b) < 2 * r + 0.3:
                    continue
                for m, (px, py) in zip(g.g, copies):
                    k = (kind, round(px, 2), round(py, 2))
                    if k in seen:
                        continue
                    seen.add(k)
                    d = {"doodad": kind, "x": px, "y": py, "facing": g.turn(m, round(facing, 1))}
                    if foot:
                        d["scale"] = round(r * cs / BASE_R[kind], 2)
                        d["blocking"] = True
                        d["radius"] = round(r * cs, 2)
                        blockers.append((px, py, r))
                        g.block(px, py, r)
                    else:
                        d["scale"] = round(scale_rng[0] + (scale_rng[1] - scale_rng[0]) * t, 2)
                    out.append(d)
    return out


def forest(g, spec: dict, sites: list, starts: list, lanes: list, cs: float) -> list:
    """Dense giant-mushroom stands (mushroom_forest): every free canonical spot off the lanes."""
    rows = []
    step = spec.get("forest_step", 4)
    for cy in range(2, g.h - 2, step):
        for cx in range(2, g.w - 2, step):
            if not g.canonical(cx, cy):
                continue
            if g.cell_noise(cx, cy, 31) < spec.get("forest", 0.0):
                rows.append((cx, cy))
    out, seen = [], set()
    for cx, cy in rows:
        r = (1.2 + 0.5 * g.cell_noise(cx, cy, 32)) / cs * 1.6
        x, y = cx + 0.5, cy + 0.5
        copies = [(m, g.apply(m, x, y)) for m in g.g]
        free = all(g.get(int(px), int(py)) in WALK - {BRIDGE} and not g.blocked[int(py) * g.w + int(px)]
                   and all(math.hypot(px - s["x"], py - s["y"]) > s["clear"] + r + 1 for s in sites)
                   and all(math.hypot(px - p[0], py - p[1]) > 10 for p in starts)
                   and all(_seg_dist(px, py, a, b) > LANE_HALF + 1.5 + r for a, b in lanes)
                   for _m, (px, py) in copies)
        if not free:
            continue
        for m, (px, py) in copies:
            if (round(px, 2), round(py, 2)) in seen:
                continue
            seen.add((round(px, 2), round(py, 2)))
            out.append({"doodad": "mushroom_giant", "x": px, "y": py, "facing": g.turn(m, 40.0),
                        "scale": round(r * cs / BASE_R["mushroom_giant"], 2), "blocking": True, "radius": round(r * cs, 2)})
            g.block(px, py, r)
    return out
