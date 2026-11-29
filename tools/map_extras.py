"""Shortcuts, landmarks and reserved objective spots for the expansion and biome maps (docs/MAPS.md).

- reserve(): before props. One tunnel pair (neutral_burrow_entrance) per base from beside the natural to
  a site nearer the middle, a shortcut past the main lane; and 4 objective_site spots per map for the
  later Mutagen Crystal (docs/NEXT_MAP_OBJECTIVE.md), off the bases, on open ground. Both are kept free
  of props (returned as small reserved discs the prop placers treat like sites).
- landmarks(): after props. A centrepiece at the map centre (giant stump, giant seed or a ruin arch by
  theme; a ring of small fungi or stones when the centre is a pond or a site), a lookout rock beside
  each natural (blocking, decoration only: the sim has no neutral vision towers), an ancient nest or
  ruin ring between the natural and the third, and fallen logs along every leaf bridge.
Everything is authored once in base 0's frame (cells) and stamped by the symmetry group, so it is as
fair as the terrain. The blocking ones block cells (g.block) before the generator's reach checks run.
"""

from __future__ import annotations

import math

from cave_carve import _seg_dist
from expansion_field import BRIDGE
from expansion_sites import snap
from prop_table import props as prop_entries

BURROW = "neutral_burrow_entrance"
LANE_HALF = 4.0
# Offset (degrees) from the main's direction to an objective spot: between two bases of the group.
OBJ_TURN = {"c2": 90.0, "c4": 45.0, "d4": 22.5}
CENTRE = {"meadow": "stump_giant", "swamp": "stump_giant", "grove": "seed_giant", "flats": "seed_giant",
          "desert": "ruin_arch", "canyon": "ruin_arch"}
RING = {"meadow": "mushroom_cluster", "swamp": "mushroom_cluster", "grove": "fairy_ring", "flats": "pebble_frozen",
        "desert": "stone_small", "canyon": "stone_small"}
NEST = {"desert": "ruin_ring", "canyon": "ruin_ring", "flats": "ruin_ring"}


def _cell(p) -> tuple:
    return math.floor(p[0]) + 0.5, math.floor(p[1]) + 0.5


def _copies(g, p) -> list:
    out = []
    for m in g.g:
        q = g.apply(m, p[0], p[1])
        if all(math.dist(q, o) > 1e-6 for _m, o in out):
            out.append((m, q))
    return out


def _spread(copies, min_gap: float) -> bool:
    pts = [q for _m, q in copies]
    return all(math.dist(a, b) >= min_gap for i, a in enumerate(pts) for b in pts[:i])


def _open(g, p, r: float, sites: list, taken: list, pad: float) -> bool:
    """Free ground (no water, cliff, bridge or blocker) within r of p, outside every site and taken disc."""
    for y in range(int(p[1] - r) - 1, int(p[1] + r) + 2):
        for x in range(int(p[0] - r) - 1, int(p[0] + r) + 2):
            if math.hypot(x + 0.5 - p[0], y + 0.5 - p[1]) <= r + 0.5 and \
                    (not g.ground(x, y) or g.get(x, y) == BRIDGE):
                return False
    return all(math.dist(p, (s["x"], s["y"])) >= s["clear"] + pad for s in sites) and \
        all(math.dist(p, (t["x"], t["y"])) >= t["clear"] + pad for t in taken)


def _spec_pts(g, sp) -> list:
    c = (g.w / 2, g.h / 2)
    return [(snap(c, dx, dy), lid) for dx, dy, lid in sp["sites"]]


def _clear_at(sites: list, p) -> float:
    return min(sites, key=lambda s: math.dist(p, (s["x"], s["y"])))["clear"]


def reserve(g, sp: dict, sites: list) -> dict:
    centre = (g.w / 2, g.h / 2)
    pts = _spec_pts(g, sp)
    taken, burrows = [], []
    # Tunnel pair: natural -> the farthest rich or standard site that lies nearer the middle.
    nat = pts[1][0]
    far = [p for p, lid in pts[2:] if lid in ("rich", "standard") and math.dist(p, centre) < math.dist(nat, centre)]
    if far and sp.get("burrows", True):
        tgt = max(far, key=lambda p: math.dist(p, nat))
        ends = []
        for a, b in ((nat, tgt), (tgt, nat)):
            base = math.atan2(b[1] - a[1], b[0] - a[0])
            for turn in (0, 25, -25, 50, -50, 75, -75):
                ang = base + math.radians(turn)
                d = _clear_at(sites, a) + 2.5
                p = _cell((a[0] + d * math.cos(ang), a[1] + d * math.sin(ang)))
                cps = _copies(g, p)
                if _spread(cps, 8) and all(g.wide(int(q[0]), int(q[1])) and _open(g, q, 1.5, sites, taken, 1.0)
                                           for _m, q in cps):
                    ends.append(p)
                    taken += [{"x": q[0], "y": q[1], "clear": 2.5} for _m, q in cps]
                    break
        if len(ends) == 2:
            for m in g.g:
                pair = (g.apply(m, *ends[0]), g.apply(m, *ends[1]))
                if all(math.dist(pair[0], o[0]) > 1e-6 for o in burrows):
                    burrows.append(pair)
    objectives = objective_spots(g, pts[0][0], sp["group"], sites, taken)
    return {"burrows": burrows, "objectives": objectives, "reserved": taken}


def objective_spots(g, main, group: str, sites: list, taken: list, room: float = 2.5) -> list:
    """4 (at most 5) objective spots between bases at a few radii, two orbits on a duel map; appends
    their discs to taken. Shared with tools/gen_cave_map.py."""
    centre = (g.w / 2, g.h / 2)
    out: list = []
    vx, vy = main[0] - centre[0], main[1] - centre[1]
    for tm in (1.0, 0.5, 1.5, 0.25, 1.75, 0.75, 1.25, 0.0, 0.125, 1.875):
        turn = math.radians(OBJ_TURN.get(group, 90.0) * tm)
        rx, ry = vx * math.cos(turn) - vy * math.sin(turn), vx * math.sin(turn) + vy * math.cos(turn)
        for f in (0.55, 0.4, 0.7, 0.3, 0.85, 0.48, 0.62, 0.2, 0.25, 0.35, 0.45, 0.5, 0.6, 0.65, 0.75, 0.8):
            if len(out) >= 4:
                return out
            p = _cell((centre[0] + rx * f, centre[1] + ry * f))
            cps = _copies(g, p)
            if len(out) + len(cps) > 5 or not _spread(cps, 10):
                continue
            if all(_open(g, q, room, sites, taken, 2.0) and g.wide(int(q[0]), int(q[1])) for _m, q in cps):
                out += [q for _m, q in cps]
                taken += [{"x": q[0], "y": q[1], "clear": 3.5} for _m, q in cps]
    return out


def _put(g, out: list, kind: str, p, facing: float, scale: float, block_r: float = 0.0) -> None:
    for m, q in _copies(g, p):
        d = {"doodad": kind, "x": q[0], "y": q[1], "facing": round(g.turn(m, facing) % 360, 1) % 360, "scale": round(scale, 2)}
        if block_r > 0:
            d["blocking"] = True
            d["radius"] = round(block_r, 2)
        out.append(d)


def landmarks(g, sp: dict, sites: list, lanes: list, reserved: list, cs: float) -> list:
    theme = sp.get("theme", "meadow")
    table = prop_entries()
    centre = (g.w / 2, g.h / 2)
    out: list = []
    blocks: list = []

    def place_blocker(kind: str, p, scale: float, lane_ok: bool = False) -> bool:
        r = table[kind]["block"] * scale / cs
        cps = _copies(g, p)
        if not _spread(cps, 2 * r + 2) or not all(_open(g, q, r + 1.0, sites, reserved, r + 1.0) for _m, q in cps):
            return False
        if not lane_ok and any(_seg_dist(q[0], q[1], a, b) < LANE_HALF + r for _m, q in cps for a, b in lanes):
            return False
        if any(math.dist(q, b[:2]) < r + b[2] + 1 for _m, q in cps for b in blocks):
            return False
        _put(g, out, kind, p, 30.0, scale, r * cs)
        for _m, q in cps:
            g.block(q[0], q[1], r)
            blocks.append((q[0], q[1], r))
        return True

    # Centrepiece: on free ground at the centre, else a ring of small fungi or stones round what is there.
    if not place_blocker(CENTRE.get(theme, "stump_giant"), centre, 1.15, lane_ok=True):
        kind = RING.get(theme, "mushroom_cluster")
        for rad in range(4, 16):
            ring = [(centre[0] + rad * math.cos(math.radians(22.5 + 45 * i)), centre[1] + rad * math.sin(math.radians(22.5 + 45 * i)))
                    for i in range(8)]
            if all(g.ground(int(x), int(y)) and _open(g, (x, y), 0.5, sites, reserved, 0.5) for x, y in ring):
                for x, y in ring:
                    _put(g, out, kind, (x, y), 0.0, 1.2)
                break
    pts = _spec_pts(g, sp)
    main, nat = pts[0][0], pts[1][0]
    # Lookout rock beside the natural, off its lanes.
    ux, uy = nat[0] - main[0], nat[1] - main[1]
    n = math.hypot(ux, uy) or 1.0
    done = False
    for extra in (3.0, 5.0, 7.0):
        for side in (1, -1):
            d = _clear_at(sites, nat) + extra
            p = _cell((nat[0] - side * uy / n * d, nat[1] + side * ux / n * d))
            if not done and place_blocker("lookout_rock", p, 1.1):
                done = True
    # An ancient nest (or ruin ring) between the natural and the third site: walkable decoration.
    if len(pts) > 2:
        a, b = pts[1][0], pts[2][0]
        p = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        if g.ground(int(p[0]), int(p[1])) and _open(g, p, 1.0, sites, reserved, 1.0):
            _put(g, out, NEST.get(theme, "nest_ancient"), p, 15.0, 1.0)
    # Fallen logs along both edges of every leaf bridge.
    for a, b in sp.get("bridges", []):
        a, b = snap(centre, *a), snap(centre, *b)
        L = math.dist(a, b)
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        nx, ny = -math.sin(ang), math.cos(ang)
        k = max(1, int(L * cs / 12.0))
        for side in (1.6, -1.6):
            for i in range(k):
                t = (i + 0.5) / k
                _put(g, out, "log_bridge", (a[0] + (b[0] - a[0]) * t + nx * side, a[1] + (b[1] - a[1]) * t + ny * side),
                     math.degrees(ang) % 360, L * cs / k / 6.0)
    return out
