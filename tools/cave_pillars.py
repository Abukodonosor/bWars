"""Rock pillars and fungus stands in the underground maps (tools/gen_cave_map.py, docs/MAPS.md).

The big prop kit walls the caves too: in wide chambers (a disc of OPEN cells all floor) a pillar of one
or two overlapping big props stands, so fights flow round it. Placed on one cell per symmetry orbit and
stamped by the group; footprints are round and quantized like tools/prop_walls.py, so blocked cells are
exactly symmetric. A pillar never stands in a tunnel (the open disc is far wider than the pillar), near
a start, a resource patch, a burrow end or an objective spot. gen_cave_map.py re-runs its 3-wide reach,
min_path and fairness checks with the pillar cells walled (with_pillars) for every new pillar orbit and
drops an orbit that fails, so pillars cannot break a map.
"""

from __future__ import annotations

import math
from contextlib import contextmanager

from cave_carve import WALL
from prop_table import props as load_props

TABLE = load_props()
OPEN = 3.5    # cells of floor all round a pillar's centre (tunnels are 3 wide, so never in one)
GAP = 8.0     # cells between pillar centres
ORBITS = {"stone": 10, "nest": 3, "anthill": 3}   # pillar orbits per map (default 5)

KINDS = {
    "cave": [("boulder_huge", 3.0), ("crystal_giant", 2.6), ("boulder_huge_cracked", 3.0), ("glowcap_giant", 1.8)],
    "nest": [("bracket_giant", 2.4), ("glowcap_giant", 1.8), ("stalk_tower", 1.8)],
    "tree": [("bracket_giant", 2.6), ("stalk_tower", 1.8)],
    "log": [("bracket_giant", 2.4), ("toadstool_giant", 1.7), ("glowcap_giant", 1.8)],
    "anthill": [("boulder_huge", 2.8), ("standing_stone", 2.2)],
    "stone": [("boulder_huge", 3.2), ("boulder_huge_cracked", 2.8)],
}


def _q(v: float) -> float:
    return round(v * 4) / 4


def place(g, theme: str, avoid: list, cs: float, ok=None) -> list:
    """Pillar doodads (world units). avoid: [(x, y, clear)] in cells. ok(doodads) -> bool vets each new
    orbit with the map's own checks (gen_cave_map.py); an orbit that fails is dropped."""
    kinds = KINDS.get(theme, KINDS["cave"])
    out, centres = [], []
    cand = sorted(((g.cell_noise(cx, cy, 61), cx, cy) for cy in range(g.h) for cx in range(g.w)
                   if g.canonical(cx, cy) and _open(g, (cx + 0.5, cy + 0.5))))
    orbits = 0
    for _n, cx, cy in cand:
        if orbits >= ORBITS.get(theme, 5):
            break
        p = (cx + 0.5, cy + 0.5)
        copies = [(m, g.apply(m, *p)) for m in g.g]
        if len({(round(q[0], 2), round(q[1], 2)) for _m, q in copies}) < len(copies):
            continue
        if min(math.dist(a, b) for _m, a in copies for _n, b in copies if a != b) < GAP:
            continue
        if not all(_open(g, q) and all(math.dist(q, (x, y)) > c for x, y, c in avoid)
                   and all(math.dist(q, o) > GAP for o in centres) for _m, q in copies):
            continue
        kind, sc = kinds[int(g.cell_noise(cx, cy, 62) * len(kinds))]
        ang = g.cell_noise(cx, cy, 63) * 2 * math.pi
        r = TABLE[kind]["block"] * sc / cs
        parts = [(kind, p, sc)]
        if g.cell_noise(cx, cy, 64) < 0.6:   # a smaller second piece leaning on the first: a stand
            k2, s2 = kinds[int(g.cell_noise(cx, cy, 65) * len(kinds))]
            s2 = TABLE[k2]["scale"][0]
            r2 = TABLE[k2]["block"] * s2 / cs
            d = r + r2 * 0.6
            p2 = (p[0] + d * math.cos(ang), p[1] + d * math.sin(ang))
            if all(_open(g, g.apply(m, *p2), r2 + 3.0) for m in g.g):   # keeps a 3-cell way round it
                parts.append((k2, p2, s2))
        new = []
        for kind_, (x, y), s in parts:
            x, y = _q(x), _q(y)
            for m in g.g:
                px, py = g.apply(m, x, y)
                new.append({"doodad": kind_, "x": px * cs, "y": py * cs, "facing": g.turn(m, round(math.degrees(ang), 1)),
                            "scale": s, "blocking": True, "radius": round(TABLE[kind_]["block"] * s, 2)})
        if ok is not None and not ok(out + new):
            continue
        out += new
        centres += [q for _m, q in copies]
        orbits += 1
    return out


def _open(g, p, rad: float = OPEN) -> bool:
    for y in range(int(p[1] - rad), int(p[1] + rad) + 1):
        for x in range(int(p[0] - rad), int(p[0] + rad) + 1):
            if math.dist((x + 0.5, y + 0.5), p) <= rad and not g.ground(x, y):
                return False
    return True


@contextmanager
def with_pillars(g, dds: list, cs: float):
    """The grid with every pillar footprint walled (cells whose centre is inside), restored after."""
    saved = list(g.cells)
    for d in dds:
        px, py, r = d["x"] / cs, d["y"] / cs, d["radius"] / cs
        for y in range(int(py - r) - 1, int(py + r) + 2):
            for x in range(int(px - r) - 1, int(px + r) + 2):
                if 0 <= x < g.w and 0 <= y < g.h and (x + 0.5 - px) ** 2 + (y + 0.5 - py) ** 2 <= r * r:
                    g.cells[y * g.w + x] = WALL
    try:
        yield g
    finally:
        g.cells[:] = saved
