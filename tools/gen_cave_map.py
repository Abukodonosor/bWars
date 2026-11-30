#!/usr/bin/env python3
"""Generate the underground maps: caves, nests, a tree hollow, a rotting log, an anthill, under a stone.

Usage:
    python3 tools/gen_cave_map.py [--check] [--only ID]

Each map carves chambers and tunnels out of solid wall (tools/cave_layouts.py),
roughens the edges with symmetric noise and one cellular-automaton pass, then
checks the result: exact symmetry (2: half turn, 4: quarter turns or x/y
mirrors, 8: all eight square symmetries), every start reachable from every
other through tunnels at least 3 cells wide (tunnel_width), no two starts
closer than min_path cells of walking, and equal resources per base. Seeded,
deterministic, stdlib only. --check exits 1 if a file on disk is stale.
See docs/MAPS.md; validate with tools/validate_maps.py.
"""

from __future__ import annotations

import argparse
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import cave_pillars  # noqa: E402
from cave_carve import WALL, FLOOR, MUD, WATER, CHASM, GROUND, Grid  # noqa: E402
from cave_layouts import LAYOUTS  # noqa: E402
from cave_themes import DOODADS, terrain_types  # noqa: E402
from map_extras import objective_spots  # noqa: E402
from map_json import dumps  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
CS = 2.0
BURROW = "neutral_burrow_entrance"

R = {"layout": "radial", "angle0": 225.0, "group": "c2"}
MAPS = [
    dict(R, id="cave_duel", theme="cave", name="Cave Duel", players=2, width=112, height=112, base_r=0.36,
         centre_r=14, min_path=60, seed=101,
         description="Two cave chambers joined by winding tunnels. A chasm rings the crystal island in the middle."),
    dict(R, id="cave_quad", theme="cave", name="Crystal Quad", players=4, width=128, height=128, group="c4",
         base_r=0.36, centre_r=15, min_path=50, seed=202,
         description="Four caves round a central cavern. Bridges cross the chasm; side caves hide glowing crystals."),
    dict(R, id="nest_colony", theme="nest", name="Nest Colony", players=8, width=160, height=160, group="d4",
         angle0=22.5, base_r=0.40, centre_r=18, base_room=9.5, min_path=32, seed=303,
         description="An ant nest: eight brood chambers on radial tunnels round the queen chamber."),
    dict(R, id="tree_hollow", theme="tree", name="Tree Hollow", players=2, width=112, height=112, base_r=0.36,
         centre_r=17, min_path=60, seed=404,
         description="Inside a hollow trunk: shaft rooms round living wood, root tunnels, sap pools, knot-hole light."),
    dict(R, id="rotten_log", theme="log", name="Rotten Log", layout="long_log", players=4, width=176, height=96,
         group="v4", base_r=0.0, centre_r=11, min_path=40, seed=505,
         description="One long corridor down a rotting log, beetle tunnels and side chambers off it."),
    dict(R, id="anthill_core", theme="anthill", name="Anthill Core", players=8, width=160, height=160, group="d4",
         angle0=22.5, base_r=0.40, centre_r=14, base_room=9.5, min_path=32, seed=606,
         description="Layered galleries inside an anthill dome: ring tunnels linked by staggered spokes."),
    dict(R, id="under_stone", theme="stone", name="Under the Stone", layout="open_cavern", players=2, width=104,
         height=104, base_r=0.32, centre_r=10, min_path=40, seed=707,
         description="A flat damp cavern under a stone, held up by pillars. Pill-bug tunnels run round the rim."),
]


def carve(sp: dict) -> tuple[Grid, dict]:
    plan = LAYOUTS[sp["layout"]](sp, random.Random(sp["seed"]))
    g = Grid(sp["width"], sp["height"], sp["group"], sp["seed"])
    for code, shape in plan["layers"]:
        g.stamp(shape, code)
    g.roughen(sp.get("rough", 0.4))
    for y in range(g.h):
        for x in range(g.w):
            if min(x, y, g.w - 1 - x, g.h - 1 - y) < 2:
                g.cells[y * g.w + x] = WALL
    g.enforce_width()
    sx, sy = plan["start"]
    g.drop_unreachable(int(sx), int(sy))
    return g, plan


def orbit(g: Grid, x: float, y: float) -> list:
    return [g.apply(m, x, y) for m in g.g]


def check(sp: dict, g: Grid, plan: dict, starts: list, res: list) -> None:
    ident = sp["id"]
    for y in range(g.h):
        for x in range(g.w):
            for m in g.g:
                tx, ty = g.apply(m, x + 0.5, y + 0.5)
                assert g.get(int(tx), int(ty)) == g.get(x, y), f"{ident}: not symmetric at {x},{y}"
    for kind, _a, x, y in res:
        assert g.ground(int(x), int(y)), f"{ident}: {kind} patch at {x},{y} is not on ground"
    profile = None
    for i, (x, y) in enumerate(starts):
        dist = g.distances(int(x), int(y), big=True)
        for j, (ox, oy) in enumerate(starts):
            d = dist.get((int(ox), int(oy)))
            assert d is not None, f"{ident}: start {j} not reachable from start {i} by a 3-wide path"
            assert i == j or d >= sp["min_path"], f"{ident}: starts {i} and {j} only {d} cells apart"
        near = sorted(min((dist.get((int(r[2]) + dx, int(r[3]) + dy), 10 ** 6) for dx in (-2, 0, 2) for dy in (-2, 0, 2)))
                      for r in res)
        assert max(near) < 10 ** 6, f"{ident}: a resource is out of reach"
        assert profile is None or near == profile, f"{ident}: unequal resources at start {i}"
        profile = near


def heights(g: Grid) -> list:
    out = []
    for vy in range(g.h + 1):
        row = []
        for vx in range(g.w + 1):
            near = {g.get(x, y) for x in (vx - 1, vx) for y in (vy - 1, vy)}
            n = g.noise(2 * vx - g.w, 2 * vy - g.h, 5)
            if near == {WALL}:
                row.append(24 + int(n * 16))
            elif near == {CHASM}:
                row.append(-40)
            elif near == {WATER}:
                row.append(-6)
            elif near == {MUD}:
                row.append(-1)
            else:
                row.append(int(n * 3) if not near & {WALL, CHASM, WATER} else 0)
        out.append(row)
    return out


def doodads(sp: dict, g: Grid, plan: dict, starts: list, res: list) -> list:
    kinds = DOODADS[sp["theme"]]
    picks = []
    for kind, x, y, scale in plan["doodads"]:
        picks.append((kind, x, y, scale, 0.0))
    for kind, _a, x, y in plan["res"]:
        for k, (dx, dy) in enumerate(((1.5, 1.5), (-1.5, 1.0))):
            if g.ground(int(x + dx), int(y + dy)):
                picks.append((kinds[kind][k % len(kinds[kind])], x + dx, y + dy, 1.0, 45.0 * k))
    for cy in range(g.h):
        for cx in range(g.w):
            if not g.ground(cx, cy) or not g.canonical(cx, cy):
                continue
            p = (cx + 0.5, cy + 0.5)
            if any((p[0] - s[0]) ** 2 + (p[1] - s[1]) ** 2 < 64 for s in starts) or \
                    any((p[0] - r[2]) ** 2 + (p[1] - r[3]) ** 2 < 9 for r in res):
                continue
            n, pick = g.cell_noise(cx, cy, 7), g.cell_noise(cx, cy, 8)
            edge = any(g.get(cx + dx, cy + dy) == WALL for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            pool = kinds["edge"] if edge else kinds["floor"]
            if n < (0.06 if edge else 0.012):
                picks.append((pool[int(pick * len(pool))], p[0], p[1], round(0.8 + 0.5 * n * 10, 2), round(pick * 359, 1)))
    out, seen = [], set()
    for kind, x, y, scale, facing in picks:
        for m in g.g:
            px, py = g.apply(m, x, y)
            if (kind, px, py) not in seen:
                seen.add((kind, px, py))
                out.append({"doodad": kind, "x": px * CS, "y": py * CS, "facing": g.turn(m, facing), "scale": min(scale, 2.0)})
    return out


def build(sp: dict) -> dict:
    assert sp["width"] % 2 == 0 and sp["height"] % 2 == 0, "even sizes keep cell centres on the symmetry"
    g, plan = carve(sp)
    starts = orbit(g, *plan["start"])
    res = [(kind, amount, x, y) for kind, amount, bx, by in plan["res"] for x, y in orbit(g, bx, by)]
    check(sp, g, plan, starts, res)
    oid = 1
    resources = []
    for kind, amount, x, y in res:
        resources.append({"id": oid, "resource": kind, "amount": amount, "x": x * CS, "y": y * CS})
        oid += 1
    buildings = []
    for a, b in plan["burrows"]:
        for m in g.g:
            ends = [g.apply(m, *a), g.apply(m, *b)]
            assert all(g.wide(int(x), int(y)) for x, y in ends), f"{sp['id']}: burrow end in a tight spot"
            tid = len(buildings) // 2 + 1
            for k, (x, y) in enumerate(ends):
                buildings.append({"id": oid + k, "building": BURROW, "owner": -1, "x": x * CS, "y": y * CS,
                                  "tunnel_id": tid, "linked_to": oid + 1 - k})
            oid += 2
    # Reserved spots for the later Mutagen Crystal objective (docs/NEXT_MAP_OBJECTIVE.md), off bases and patches.
    avoid = [{"x": x, "y": y, "clear": 9.0} for x, y in starts] + [{"x": r[2], "y": r[3], "clear": 3.0} for r in res] \
        + [{"x": b["x"] / CS, "y": b["y"] / CS, "clear": 3.0} for b in buildings]
    objectives = objective_spots(g, starts[0], sp["group"], avoid, [], room=1.0)  # tunnels are narrow
    # Rock pillars and fungus stands in the wide chambers (big prop kit); the checks run again with them walled.
    keep = [(x, y, 12.0) for x, y in starts] + [(r[2], r[3], 5.0) for r in res] \
        + [(b["x"] / CS, b["y"] / CS, 5.0) for b in buildings] + [(x, y, 6.0) for x, y in objectives]
    def passes(dds: list) -> bool:
        with cave_pillars.with_pillars(g, dds, CS):
            try:
                check(sp, g, plan, starts, res)
            except AssertionError:
                return False
        return True

    pillars = cave_pillars.place(g, sp["theme"], keep, CS, ok=passes)
    dds = []
    for d in doodads(sp, g, plan, starts, res) + pillars:
        dds.append(dict({"id": oid}, **d))
        oid += 1
    n = sp["players"]
    w, h = g.w * CS, g.h * CS
    return {
        "format": 1, "id": sp["id"], "name": sp["name"], "description": sp["description"],
        "author": "Bug Wars team", "theme": sp["theme"], "players": n, "width": g.w, "height": g.h,
        "cell_size": CS, "height_scale": 0.1, "day_night": {"enabled": False},
        "terrain_types": terrain_types(sp["theme"]),
        "terrain": ["".join(B36[g.cells[y * g.w + x]] for x in range(g.w)) for y in range(g.h)],
        "heights": heights(g),
        "start_locations": [{"player": i, "x": x * CS, "y": y * CS, "team": 1 + (2 * i) // n}
                            for i, (x, y) in enumerate(starts)],
        "resources": resources, "buildings": buildings, "units": [], "creep_camps": [], "doodads": dds,
        "regions": [{"id": oid, "name": "center", "x": w / 2 - 12, "y": h / 2 - 12, "w": 24.0, "h": 24.0}],
        "objective_sites": [{"id": oid + 1 + k, "x": x * CS, "y": y * CS, "kind": "objective_site"}
                            for k, (x, y) in enumerate(objectives)],
        "triggers": [],
    }


def render(doc: dict) -> str:
    """The editor's map layout, so an unchanged save in the editor is byte-identical."""
    return dumps(doc)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true", help="exit 1 if a map on disk is out of date")
    ap.add_argument("--only", help="generate one map id")
    args = ap.parse_args()
    stale = 0
    for sp in MAPS:
        if args.only and sp["id"] != args.only:
            continue
        text = render(build(sp))
        path = REPO_ROOT / "maps" / f"{sp['id']}.json"
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != text:
                print(f"stale: {path.relative_to(REPO_ROOT)}")
                stale += 1
        else:
            path.write_text(text, encoding="utf-8")
            print(f"wrote {path.relative_to(REPO_ROOT)} ({sp['players']} starts, theme {sp['theme']})")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
