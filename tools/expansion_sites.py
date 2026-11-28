"""Expansion sites for tools/gen_expansion_map.py: each site is a free colony ring plus its own
patch of mineral and food nodes, stamped from a layout in data/maps/site_layouts.json.

Minerals sit on an arc behind the ring (away from the map centre), food on the flanks, with a
decor prop (berry bush, sap bead, larva nest) beside each food node. A site on the symmetry
centre gets its nodes on a full ring instead, so every symmetry maps the patch onto itself.
All positions here are in cells; the generator converts to world units.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
LAYOUTS = REPO_ROOT / "data" / "maps" / "site_layouts.json"


def load_layouts() -> dict:
    return {lay["id"]: lay for lay in json.loads(LAYOUTS.read_text(encoding="utf-8"))["layouts"]}


def snap(centre, dx: float, dy: float) -> tuple:
    """Cell centre near centre + (dx, dy): the symmetries map cell centres onto cell centres exactly.
    The map centre itself (a vertex, the fixed point) stays put."""
    if dx == 0 and dy == 0:
        return centre
    return math.floor(centre[0] + dx) + 0.5, math.floor(centre[1] + dy) + 0.5


def _key(x: float, y: float) -> tuple:
    return round(x, 2), round(y, 2)


def canonical_nodes(c, lay: dict, cs: float, centre) -> list:
    """[(resource, amount, x, y, node_radius, decor or None)] for one site, in cells."""
    mn, fd = lay["minerals"], lay["food"]
    ring = (lay["radius"] + lay["node_gap"]) / cs
    dx, dy = c[0] - centre[0], c[1] - centre[1]
    out = []
    if abs(dx) < 1e-6 and abs(dy) < 1e-6:
        # Full ring: even counts are invariant under the half turn about the centre.
        for i in range(mn["count"]):
            a = 2 * math.pi * (i + 0.5) / mn["count"]
            out.append(("minerals", mn["amount"], c[0] + ring * math.cos(a), c[1] + ring * math.sin(a), mn["node_radius"], None))
        for j in range(fd["count"]):
            a = 2 * math.pi * j / fd["count"]
            r2 = ring + 1.6
            out.append(("food", fd["amount"], c[0] + r2 * math.cos(a), c[1] + r2 * math.sin(a), fd["node_radius"],
                        fd["decor"][j % len(fd["decor"])]))
        return out
    back = math.atan2(dy, dx)
    step = (2 * mn["node_radius"] + 0.45) / (ring * cs)
    for i in range(mn["count"]):
        a = back + (i - (mn["count"] - 1) / 2) * step
        out.append(("minerals", mn["amount"], c[0] + ring * math.cos(a), c[1] + ring * math.sin(a), mn["node_radius"], None))
    half = (mn["count"] - 1) / 2 * step
    flank = half + math.radians(34)
    angles = []
    for j in range(fd["count"]):
        side = 1 if j % 2 == 0 else -1
        angles.append(back + side * (flank + (j // 2) * math.radians(24)))
    for j, a in enumerate(angles):
        out.append(("food", fd["amount"], c[0] + ring * math.cos(a), c[1] + ring * math.sin(a), fd["node_radius"],
                    fd["decor"][j % len(fd["decor"])]))
    return out


def stamp(g, spec_sites: list, layouts: dict, cs: float) -> dict:
    """Sites, nodes and food decor for every symmetry copy.
    spec_sites: [(dx, dy, layout id)] in cells from the map centre, base 0's frame; the first is the main base."""
    centre = (g.w / 2, g.h / 2)
    sites, nodes, decor = [], [], []
    seen_site, seen_node = set(), set()
    for k, (dx, dy, lid) in enumerate(spec_sites):
        lay = layouts[lid]
        c = snap(centre, dx, dy)
        local = canonical_nodes(c, lay, cs, centre)
        orbit = 0
        for i, m in enumerate(g.g):
            px, py = g.apply(m, *c)
            if _key(px, py) in seen_site:
                continue
            seen_site.add(_key(px, py))
            orbit += 1
            site = {"x": px, "y": py, "radius": lay["radius"], "layout": lid, "richness": lay["richness"],
                    "clear": (lay["radius"] + lay["node_gap"]) / cs + 2.2, "guard": lay.get("guard")}
            if k == 0:
                site["player"] = i
            sites.append(site)
        placed = 0
        for m in g.g:
            for res, amount, x, y, nr, dec in local:
                px, py = g.apply(m, x, y)
                if (res,) + _key(px, py) in seen_node:
                    continue
                seen_node.add((res,) + _key(px, py))
                placed += 1
                nodes.append({"resource": res, "amount": amount, "x": px, "y": py, "radius": nr})
                if dec:
                    sx, sy = g.apply(m, *c)
                    d = math.hypot(px - sx, py - sy) or 1.0
                    decor.append({"doodad": dec, "x": px + (px - sx) / d * 1.0, "y": py + (py - sy) / d * 1.0,
                                  "facing": g.turn(m, 30.0 * (len(decor) % 12)), "scale": 1.0})
        assert placed == orbit * len(local), f"site {k} ({lid}): resource patch is not symmetric ({placed} nodes)"
    return {"sites": sites, "nodes": nodes, "decor": decor}


def guard_camps(sites: list, presets: dict, radii: dict, preset_id: str, cs: float) -> list:
    """A neutral camp on each guarded (gold) site: creeps ring the colony spot until cleared."""
    out = []
    preset = presets.get(preset_id)
    if preset is None:
        return out
    units = preset["units"]
    big = max(radii.get(u, 0.6) for u in units)
    ring = (1.0 + 1.6 * big + 0.3 * len(units)) / cs
    for s in sites:
        if not s.get("guard"):
            continue
        creeps = []
        for j, u in enumerate(units):
            a = 2 * math.pi * j / len(units)
            creeps.append({"unit": u, "x": s["x"] + ring * math.cos(a), "y": s["y"] + ring * math.sin(a),
                           "facing": round(math.degrees(a + math.pi) % 360, 1)})
        out.append({"preset": preset, "x": s["x"], "y": s["y"], "creeps": creeps})
    return out
