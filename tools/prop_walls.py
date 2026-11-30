"""Big props as the map's boundaries (docs/MAPS.md): no cliffs or plateaus, the world is walled by
giant mushrooms, huge rocks, logs, brambles and cacti. Blocking props are the only walls; all other
ground is walkable. Called by tools/gen_expansion_map.py after the sites and reserved spots.

- enclosures: a ring of thick boulders (or mesas, bracket stumps) round each authored plateau,
  open only at its ramps (1 to 2 openings); asserted leak-free by a flood fill
- lines:      overlapping rocks along each authored ridge, cut where a lane crosses (choke points)
- masses:     wall pieces over the ground between lanes (MASS_HALF cells either side stay open),
  hugging the sites so expansions sit in nooks; the middle field stays open
- singles:    lone big props in the middle field to flank around
- crossings:  log crossings and root arches laid across long lanes, gap on the lane
Pieces are authored once in base 0's frame and stamped by the symmetry group; footprints are
round, or circles along the prop's local X ("foot" in prop_table.gd) mapped through each symmetry,
so blocked cells are exactly symmetric. Fillers next to pieces are "detail" (thinned on Low);
blocking pieces never are, so pathing never depends on quality.
"""

from __future__ import annotations

import math
import random

from cave_carve import _seg_dist
from expansion_field import BRIDGE, WALK
from expansion_sites import snap
from prop_kits import kit_for
from prop_table import props as load_props

TABLE = load_props()
CHOKE_HALF = 2.8   # cells kept open either side of a lane where a wall line crosses it
FIELD = 0.13       # open middle field radius, share of the map's smaller side
MASS_HALF = 3.2    # cells kept open either side of a lane by the wall masses (lanes 6.4 cells wide)


class Walls:
    def __init__(self, g, sp: dict, keep: list, cs: float):
        self.g, self.sp, self.keep, self.cs = g, sp, keep, cs
        self.kit = kit_for(sp)
        self.rng = random.Random(sp["seed"] * 7919 + 17)
        self.out, self.circ, self.seen = [], [], set()

    # --- pieces ---
    def pick(self, choices: list) -> str:
        total = sum(wt for _k, wt in choices)
        v = self.rng.uniform(0, total)
        for kind, wt in choices:
            v -= wt
            if v <= 0:
                return kind
        return choices[-1][0]

    def scale(self, kind: str, t: float | None = None) -> float:
        lo, hi = TABLE[kind]["scale"]
        return round(lo + (hi - lo) * (self.rng.random() if t is None else t), 2)

    def foot(self, kind: str, x: float, y: float, facing: float, scale: float) -> list:
        """Footprint circles (x, y, r) in cells for the canonical piece."""
        e = TABLE[kind]
        if not e.get("block"):
            return []
        a = math.radians(facing)
        k = scale / self.cs
        # Quarter cells and 0.01 world units are exact in binary and in the map file, so every symmetric
        # copy, the validator and the sim all block exactly the same cells.
        q = lambda v: round(v * 4) / 4  # noqa: E731
        return [(q(x + (lx * math.cos(a) - lz * math.sin(a)) * k), q(y + (lx * math.sin(a) + lz * math.cos(a)) * k),
                 round(r * scale, 2) / self.cs) for lx, lz, r in e.get("foot", [[0, 0, e["block"]]])]

    def free(self, circles: list, overlap: float, lanes: list | None, lane_half: float, pad: float) -> bool:
        g = self.g
        for x, y, r in circles:
            if not (2 <= x - r and x + r < g.w - 2 and 2 <= y - r and y + r < g.h - 2):
                return False
            for yy in (y - r * 0.7, y, y + r * 0.7):
                for xx in (x - r * 0.7, x, x + r * 0.7):
                    v = g.get(int(xx), int(yy))
                    if v not in WALK or v == BRIDGE:
                        return False
            if any(math.hypot(x - s["x"], y - s["y"]) < s["clear"] + r + pad for s in self.keep):
                return False
            if lanes and any(_seg_dist(x, y, a, b) < lane_half + r for a, b in lanes):
                return False
            if any(math.hypot(x - bx, y - by) < (r + br) * overlap for bx, by, br in self.circ):
                return False
        return True

    def put(self, kind: str, x: float, y: float, facing: float, scale: float, *, overlap: float = 0.5,
            lanes: list | None = None, lane_half: float = 0.0, pad: float = 0.6, detail: bool = False) -> bool:
        g = self.g
        x, y = round(x * 4) / 4, round(y * 4) / 4
        base = self.foot(kind, x, y, facing, scale)
        copies = []
        for m in g.g:
            cs_ = [(*g.apply(m, cx, cy), r) for cx, cy, r in base]
            copies.append((m, g.apply(m, x, y), cs_))
        if base:
            pts = {(round(p[0], 2), round(p[1], 2)) for _m, p, _c in copies}
            if TABLE[kind].get("foot") and (len(pts) < len(copies) or len(pts) > 1 and min(
                    math.dist(a, b) for a in pts for b in pts if a != b) < 2.2 * max(r for _x, _y, r in base)):
                return False   # a long piece on a symmetry axis would cross its own image
            if not all(self.free(c, overlap, lanes, lane_half, pad) for _m, _p, c in copies):
                return False
        else:
            if not all(g.ground(int(p[0]), int(p[1])) and self.free([(p[0], p[1], 0.3)], 0.0, None, 0, 0.2)
                       for _m, p, _c in copies):
                return False
        keys = [(kind, round(p[0], 2), round(p[1], 2)) for _m, p, _c in copies]
        if any(k in self.seen for k in keys):
            return False   # an image of an earlier piece: skip it whole, so every copy stays alike
        for (m, (px, py), cs_), key in zip(copies, keys):
            if key in self.seen:
                continue
            self.seen.add(key)
            d = {"doodad": kind, "x": px, "y": py, "facing": g.turn(m, round(facing, 1)), "scale": scale}
            if cs_:
                d["blocking"] = True
                d["radius"] = round(max(r for _x, _y, r in cs_) * self.cs, 2)
                if TABLE[kind].get("foot"):
                    d["footprint"] = [(cx, cy, round(r * self.cs, 2)) for cx, cy, r in cs_]
                for cx, cy, r in cs_:
                    self.circ.append((cx, cy, r))
                    g.block(cx, cy, r)
            if detail:
                d["detail"] = True
            self.out.append(d)
        if base and not detail:
            self.fillers(x, y, max(r for _x, _y, r in base))   # once per orbit: put() stamps them too
        return True

    def fillers(self, x: float, y: float, r: float) -> None:
        if self.rng.random() > 0.55:
            return
        for _ in range(self.rng.randint(1, 2)):
            a = self.rng.uniform(0, 2 * math.pi)
            kind = self.pick(self.kit["filler"])
            px, py = x + (r + 0.7) * math.cos(a), y + (r + 0.7) * math.sin(a)
            self.put(kind, px, py, self.rng.uniform(0, 359), self.scale(kind), detail=True)

    # --- structures ---
    def run(self, pts: list, choices: list, *, skip=None, lanes=None, lane_half: float = 0.0, inward=None) -> None:
        """Overlapping pieces along a polyline (cells), spaced so the band has no gaps. A piece that does
        not fit (a site's clear disc) retries smaller, then pulled toward `inward` (a ring's centre)."""
        for a, b in zip(pts, pts[1:]):
            length, t = math.dist(a, b), 0.0
            while t <= length:
                p = (a[0] + (b[0] - a[0]) * t / length, a[1] + (b[1] - a[1]) * t / length)
                kind = self.pick(choices)
                sc = self.scale(kind, self.rng.uniform(0.0, 0.45))
                r = TABLE[kind]["block"] * sc / self.cs
                if skip is None or not skip(p, r):
                    facing = self.rng.uniform(0, 359)
                    tries = [(p, sc), (p, TABLE[kind]["scale"][0])]
                    if inward is not None:
                        for k in (0.8, 1.6):
                            v = math.dist(p, inward)
                            tries.append(((p[0] + (inward[0] - p[0]) * k / v, p[1] + (inward[1] - p[1]) * k / v),
                                          TABLE[kind]["scale"][0]))
                    for q, s2 in tries:
                        if self.put(kind, q[0], q[1], facing, s2, overlap=0.0, lanes=lanes, lane_half=lane_half, pad=0.4):
                            break
                t += max(0.8, r * 1.05)

    def enclosures(self) -> list:
        """Rings round the plateaus; returns [(centre, radius, openings)] for the leak check."""
        g, c0, rings = self.g, (self.g.w / 2, self.g.h / 2), []
        for centre, r, ramps in self.sp.get("plateaus", []):
            c = snap(c0, *centre)
            opens = set()
            for m in g.g:
                if math.dist(g.apply(m, *c), c) < 1e-6:
                    opens.update((round(math.radians(g.turn(m, a)), 4), wd) for a, wd in ramps)
            R = r + 1.4

            def gap(p, pr, c=c, opens=opens, R=R):
                ang = math.atan2(p[1] - c[1], p[0] - c[0])
                return any(math.cos(ang - a) > 0 and abs(R * math.sin(ang - a)) < wd / 2 + 0.3 * pr for a, wd in opens)

            n = max(12, int(2 * math.pi * R / 1.3))
            ring = [(c[0] + R * math.cos(2 * math.pi * k / n), c[1] + R * math.sin(2 * math.pi * k / n)) for k in range(n + 1)]
            self.run(ring, self.kit["ring"], skip=gap, inward=c)
            rings.append((c, R, sorted(opens)))
        return rings

    def lines(self, lanes: list) -> None:
        c0 = (self.g.w / 2, self.g.h / 2)
        for line in self.sp.get("ridges", []):
            self.run([snap(c0, *p) for p in line], self.kit["line"], lanes=lanes, lane_half=CHOKE_HALF)

    def masses(self, lanes: list, starts: list) -> None:
        g, c0 = self.g, (self.g.w / 2, self.g.h / 2)
        field = FIELD * min(g.w, g.h)
        dens = self.kit["fill"]
        for cy in range(2, g.h - 2, 2):
            for cx in range(2, g.w - 2, 2):
                if not g.canonical(cx, cy):
                    continue
                x = cx + 0.5 + (g.cell_noise(cx, cy, 41) - 0.5) * 1.4
                y = cy + 0.5 + (g.cell_noise(cx, cy, 42) - 0.5) * 1.4
                if math.dist((x, y), c0) < field or any(math.dist((x, y), p) < 12 for p in starts):
                    continue
                patch = g.noise(int((2 * cx + 1 - g.w) / 11) * 11, int((2 * cy + 1 - g.h) / 11) * 11, 43)
                if patch > dens:
                    continue
                kind = self.pick(self.kit["mass"])
                self.put(kind, x, y, round(g.cell_noise(cx, cy, 44) * 359, 1), self.scale(kind),
                         overlap=0.55, lanes=lanes, lane_half=MASS_HALF, pad=0.8)

    def singles(self) -> None:
        g, c0 = self.g, (self.g.w / 2, self.g.h / 2)
        field = FIELD * min(g.w, g.h)
        for cy in range(g.h):
            for cx in range(g.w):
                d = math.dist((cx + 0.5, cy + 0.5), c0)
                if not g.canonical(cx, cy) or not 7 < d < field or g.cell_noise(cx, cy, 45) > 0.08:
                    continue
                kind = self.pick(self.kit["single"])
                self.put(kind, cx + 0.5, cy + 0.5, round(g.cell_noise(cx, cy, 46) * 359, 1), self.scale(kind),
                         overlap=2.2, pad=2.0)

    def crossings(self, lanes: list) -> None:
        kinds = self.kit["cross"]
        if not kinds:
            return
        done = 0
        for a, b in sorted(lanes, key=lambda s: -math.dist(*s)):
            if math.dist(a, b) < 16 or done >= 3:
                continue
            mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            facing = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])) + 90.0
            kind = kinds[done % len(kinds)]
            if self.put(kind, mid[0], mid[1], round(facing % 360, 1), self.scale(kind, 0.5), overlap=1.0, pad=1.0):
                done += 1


def openings(g, c, R: float) -> list:
    """Angular gaps of a ring: [(centre angle rad, width cells)] where a ray crosses no blocked cell."""
    n = 720
    free = []
    for k in range(n):
        a = 2 * math.pi * k / n
        free.append(not any(g.blocked[int(c[1] + r * math.sin(a)) * g.w + int(c[0] + r * math.cos(a))]
                            for r in (R - 2.5 + 0.25 * i for i in range(21))))
    if all(free) or not any(free):
        return []
    k0 = free.index(False)
    out, run = [], []
    for k in range(k0, k0 + n + 1):
        if free[k % n]:
            run.append(k)
        elif run:
            mid = 2 * math.pi * (run[0] + run[-1]) / 2 / n
            out.append((mid, max(1.0, R * 2 * math.pi * len(run) / n)))
            run = []
    return out


def leaks(g, rings: list) -> list:
    """Rings with too many openings, or whose inside gets out other than through one (flood fill)."""
    bad = []
    for c, R, ramps in rings:
        opens = openings(g, c, R)
        if not 1 <= len(opens) <= max(2, len(ramps)):
            bad.append((c, f"{len(opens)} openings"))
            continue

        def opening(x, y):
            ang = math.atan2(y + 0.5 - c[1], x + 0.5 - c[0])
            d = math.dist((x + 0.5, y + 0.5), c)
            return d > R - 3 and any(math.cos(ang - a) > 0 and abs(d * math.sin(ang - a)) < wd / 2 + 3.5 for a, wd in opens)
        start = (int(c[0]), int(c[1]))
        seen, todo = {start}, [start]
        while todo:
            x, y = todo.pop()
            if math.dist((x + 0.5, y + 0.5), c) > R + 4:
                bad.append((c, "leak"))
                break
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n not in seen and g.ground(*n) and not opening(*n):
                    seen.add(n)
                    todo.append(n)
    return bad


def build(g, sp: dict, keep: list, starts: list, lanes: list, cs: float) -> list:
    w = Walls(g, sp, keep, cs)
    rings = w.enclosures()
    w.lines(lanes)
    w.crossings(lanes)
    w.masses(lanes, starts)
    w.singles()
    bad = leaks(g, rings)
    assert not bad, f"{sp['id']}: base enclosure leaks at {bad}"
    return w.out
