#!/usr/bin/env python3
"""Generate the expansion maps: open meadows with many base sites (SC2 style) and giant ambient props.

Usage:
    python3 tools/gen_expansion_map.py [--check] [--only ID]

Specs are in tools/expansion_specs.py, terrain features in expansion_field.py, sites in
expansion_sites.py (layouts: data/maps/site_layouts.json), props in expansion_props.py.
Every feature is authored for base 0 and stamped by the map's symmetry group (from
cave_carve.py), so all bases are the same base. The script asserts: exact terrain and
prop symmetry, every start and every site reachable through 3-cell-wide ground (big units),
each start sees the same sorted walking distances to the sites, the natural is the nearest
expansion, every node on free ground. Seeded, deterministic, stdlib only. --check exits 1
if a file on disk is stale. Validate with tools/validate_maps.py; see docs/MAPS.md.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import expansion_props as props  # noqa: E402
import map_extras as extras  # noqa: E402
import map_frames  # noqa: E402
import prop_walls  # noqa: E402
import expansion_sites as sitemod  # noqa: E402
from expansion_field import TERRAIN_TYPES, WATER, Field  # noqa: E402
from expansion_specs import MAPS  # noqa: E402
from gen_grand_meadow import load_presets, load_unit_radii, DIFF_GUARD, DIFF_LEASH, DIFF_LEVEL  # noqa: E402
from map_json import dumps  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
CS = 2.0
GUARD_PRESET = "hard_mantis_grove"


def carve(sp: dict, layouts: dict) -> tuple:
    g = Field(sp["width"], sp["height"], sp["group"], sp["seed"])
    c = (g.w / 2, g.h / 2)
    at = lambda p: sitemod.snap(c, p[0], p[1])  # noqa: E731
    g.paint_cover()
    # No cliffs: plateaus and ridges are walled by big props (tools/prop_walls.py), the ground stays flat.
    for pts in sp.get("rivers", []):
        g.river([at(p) for p in pts])
    for centre, r in sp.get("ponds", []):
        g.stamp(("disc",) + at(centre) + (r,), WATER)
    for i, v in enumerate(g.cells):
        if v == WATER:
            g.elev[i] = -8
    for a, b in sp.get("bridges", []):
        g.bridge(at(a), at(b))
    placed = sitemod.stamp(g, sp["sites"], layouts, CS)
    for dx, dy, lid in sp["sites"]:
        lay = layouts[lid]
        g.clear_disc(at((dx, dy)), (lay["radius"] + lay["node_gap"]) / CS + 2.2)
    if sp.get("ground"):
        sp["ground"](g, sp, placed["sites"])   # biome maps repaint the ground layers (tools/biome_ground.py)
    g.edge_wall(1)
    return g, placed


def check(sp: dict, g: Field, starts: list, sites: list, nodes: list) -> None:
    ident = sp["id"]
    for y in range(g.h):
        for x in range(g.w):
            for m in g.g:
                tx, ty = g.apply(m, x + 0.5, y + 0.5)
                a, b = int(tx), int(ty)
                assert g.cells[b * g.w + a] == g.cells[y * g.w + x], f"{ident}: terrain not symmetric at {x},{y}"
                assert g.blocked[b * g.w + a] == g.blocked[y * g.w + x], f"{ident}: props not symmetric at {x},{y}"
    for n in nodes:
        assert g.ground(int(n["x"]), int(n["y"])), f"{ident}: node at {n['x']:.1f},{n['y']:.1f} not on free ground"

    def near(dist: dict, p) -> int:
        # Cells whose centre is within 3.5 of p on both axes: a window the symmetries map onto itself.
        xs = [x for x in range(int(p[0]) - 4, int(p[0]) + 5) if abs(x + 0.5 - p[0]) <= 3.5]
        ys = [y for y in range(int(p[1]) - 4, int(p[1]) + 5) if abs(y + 0.5 - p[1]) <= 3.5]
        return min(dist.get((x, y), 10 ** 6) for x in xs for y in ys)

    profile = None
    for i, s in enumerate(starts):
        dist = g.distances(int(s[0]), int(s[1]), big=True)
        for j, o in enumerate(starts):
            assert near(dist, o) < 10 ** 6, f"{ident}: start {j} not reachable from start {i} by a 3-wide path"
        row = sorted(near(dist, (t["x"], t["y"])) for t in sites)
        assert row[-1] < 10 ** 6, f"{ident}: a site is out of reach of start {i}"
        assert profile is None or row == profile, f"{ident}: unequal site distances at start {i}"
        profile = row
    d0 = g.distances(int(starts[0][0]), int(starts[0][1]), big=True)
    own = [near(d0, (t["x"], t["y"])) for t in sites if t["layout"] != "main"]
    nat = [near(d0, (t["x"], t["y"])) for t in sites if t["layout"] == "natural"]
    assert min(nat) == min(own), f"{ident}: the natural is not the nearest expansion"


def build(sp: dict, layouts: dict, presets: dict, radii: dict) -> dict:
    assert sp["width"] % 2 == 0 and sp["height"] % 2 == 0, "even sizes keep cell centres on the symmetry"
    g, placed = carve(sp, layouts)
    sites, nodes = placed["sites"], placed["nodes"]
    mains = sorted((s for s in sites if "player" in s), key=lambda s: s["player"])
    starts = [(s["x"], s["y"]) for s in mains]
    centre = (g.w / 2, g.h / 2)
    lanes = props.lanes_for(sites, starts, centre, [[(centre[0] + a[0], centre[1] + a[1]) for a in pts]
                                                      for line in sp.get("lanes", []) for pts in zip(line, line[1:])])
    # Tunnel shortcuts and objective spots first, kept free of props like the sites (tools/map_extras.py).
    extra = extras.reserve(g, sp, sites)
    keep = sites + extra["reserved"]
    # Landmarks first (centrepiece, lookout rock, ancient nest), then the big-prop walls round them.
    marks = extras.landmarks(g, sp, sites, lanes, extra["reserved"], CS)
    keep_marks = keep + [{"x": d["x"], "y": d["y"], "clear": d.get("radius", 2.0) / CS + 1.5} for d in marks
                         if d["doodad"] != "log_bridge"]
    dds = marks + prop_walls.build(g, sp, keep_marks, starts, lanes, CS)
    dds += sp.get("place", props.place)(g, sp, keep, starts, lanes, sp["seed"], CS)
    frames, border = map_frames.build(g, sp, sites, extra["burrows"], CS)
    dds += border
    check(sp, g, starts, sites, nodes)
    oid = 1
    w = lambda v: round(v * CS, 2)  # noqa: E731
    resources = []
    for n in nodes:
        resources.append({"id": oid, "resource": n["resource"], "amount": n["amount"], "x": w(n["x"]), "y": w(n["y"]),
                          "radius": n["radius"]})
        oid += 1
    buildings = []
    for tid, (a, b) in enumerate(extra["burrows"], 1):
        for k, (x, y) in enumerate((a, b)):
            buildings.append({"id": oid + k, "building": extras.BURROW, "owner": -1, "x": w(x), "y": w(y),
                              "tunnel_id": tid, "linked_to": oid + 1 - k})
        oid += 2
    camps, units = [], []
    for camp in sitemod.guard_camps(sites, presets, radii, GUARD_PRESET, CS):
        p = camp["preset"]
        diff = p["difficulty"]
        camps.append({"id": oid, "name": p["name"], "x": w(camp["x"]), "y": w(camp["y"]),
                      "guard_radius": p.get("guard_radius", DIFF_GUARD[diff]), "level": DIFF_LEVEL[diff],
                      "difficulty": diff, "hero_level": p["hero_level"], "preset": p["id"],
                      "leash_radius": p.get("leash_radius", DIFF_LEASH[diff])})
        cid = oid
        oid += 1
        for cr in camp["creeps"]:
            units.append({"id": oid, "unit": cr["unit"], "owner": -1, "x": w(cr["x"]), "y": w(cr["y"]),
                          "facing": cr["facing"], "camp": cid})
            oid += 1
    doodads = []
    for d in placed["decor"] + dds:
        o = {"id": oid, "doodad": d["doodad"], "x": w(d["x"]), "y": w(d["y"]), "facing": d["facing"], "scale": d["scale"]}
        if d.get("blocking"):
            o["blocking"] = True
            o["radius"] = d["radius"]
            if d.get("footprint"):
                o["footprint"] = [[w(x), w(y), r] for x, y, r in d["footprint"]]
        if d.get("detail"):
            o["detail"] = True
        doodads.append(o)
        oid += 1
    n = sp["players"]
    out_sites = []
    for s in sites:
        o = {"id": oid, "x": w(s["x"]), "y": w(s["y"]), "radius": s["radius"], "layout": s["layout"], "richness": s["richness"]}
        if "player" in s:
            o["player"] = s["player"]
        out_sites.append(o)
        oid += 1
    objectives = []
    for x, y in extra["objectives"]:
        objectives.append({"id": oid, "x": w(x), "y": w(y), "kind": "objective_site"})
        oid += 1
    doc = {
        "format": 1, "id": sp["id"], "name": sp["name"], "description": sp["description"], "author": "Bug Wars team",
        "players": n, "width": g.w, "height": g.h, "cell_size": CS, "height_scale": 0.1,
        "terrain_types": sp.get("terrain_types", TERRAIN_TYPES), "terrain": g.rows(), "heights": g.heights(),
        "start_locations": [{"player": i, "x": w(x), "y": w(y), "team": 1 + (2 * i) // n} for i, (x, y) in enumerate(starts)],
        "resources": resources, "buildings": buildings, "units": units, "creep_camps": camps, "doodads": doodads,
        "regions": [{"id": oid, "name": "center", "x": w(centre[0]) - 12, "y": w(centre[1]) - 12, "w": 24.0, "h": 24.0}],
        "expansion_sites": out_sites, "objective_sites": objectives, "frames": frames, "triggers": [],
    }
    if sp.get("theme"):
        doc = {**{k: doc[k] for k in ("format", "id", "name", "description", "author")}, "theme": sp["theme"], **doc}
    return doc


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true", help="exit 1 if a map on disk is out of date")
    ap.add_argument("--only", help="generate one map id")
    args = ap.parse_args()
    layouts, presets, radii = sitemod.load_layouts(), load_presets(), load_unit_radii()
    stale = 0
    for sp in MAPS:
        if args.only and sp["id"] != args.only:
            continue
        doc = build(sp, layouts, presets, radii)
        text = dumps(doc)
        path = REPO_ROOT / "maps" / f"{sp['id']}.json"
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != text:
                print(f"stale: {path.relative_to(REPO_ROOT)}")
                stale += 1
        else:
            path.write_text(text, encoding="utf-8")
            print(f"wrote {path.relative_to(REPO_ROOT)}: {sp['players']} players, {len(doc['expansion_sites'])} sites, "
                  f"{len(doc['resources'])} nodes, {len(doc['doodads'])} props ({sum(1 for d in doc['doodads'] if d.get('blocking'))} blocking)")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
