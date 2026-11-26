#!/usr/bin/env python3
"""Generate maps/grand_meadow.json: a big 1v1 map (128x128 cells = 256x256 world units, 4x Twin Hollows).

Usage:
    python3 tools/gen_grand_meadow.py [--seed N] [--out PATH] [--check]

Deterministic: the same seed and the same data/ always write the same bytes, so the map can be
regenerated after tuning anything below (layout tables are at the top). --check regenerates in
memory and exits 1 if the file on disk differs (for CI / reviews).

Layout: player 0 starts top-left, player 1 bottom-right. Everything is authored for player 0's
half and mirrored through the map centre (180 degree rotation), so the map is fair by construction.
A meandering river runs corner to corner between the halves with three leaf bridges (west,
centre, east); two tunnel pairs give fast travel along each half and one crosses the river.
Each side has: main, natural, flank third, far fourth and a contested rich patch near the centre,
11 creep camps (easy near the base, medium on the routes, hard guarding expansions, bosses off
the main paths), and two mercenary camps.

Camp compositions come from data/neutral/camp_presets, so retuning a preset and rerunning this
script updates every camp. The script asserts its own invariants (symmetry, nothing on water,
camps apart, every ground object reachable from both starts).

Stdlib only, like the validators.
"""

from __future__ import annotations

import argparse
import json
import math
import random
import sys
from collections import deque
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = REPO_ROOT / "maps" / "grand_meadow.json"
DEFAULT_SEED = 1729

W = H = 128          # cells
CELL = 2.0           # world units per cell
SIZE = W * CELL      # 256 world units

TERRAIN_TYPES = [
    {"id": "ground", "name": "Ground", "color": "#6b8a3a", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": True},
    {"id": "dirt", "name": "Dirt", "color": "#8a6a43", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": True},
    {"id": "leaves", "name": "Leaf litter", "color": "#a8732a", "pathing": ["ground", "air"], "speed": 0.8, "buildable": False, "diggable": True},
    {"id": "moss", "name": "Moss", "color": "#4f7a35", "pathing": ["ground", "air"], "speed": 0.9, "buildable": True, "diggable": True},
    {"id": "sand", "name": "Sand", "color": "#c9b27a", "pathing": ["ground", "air"], "speed": 0.85, "buildable": True, "diggable": True},
    {"id": "rock", "name": "Rock", "color": "#7d7a76", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": False},
    {"id": "water", "name": "Water", "color": "#3f6f9a", "pathing": ["air"], "speed": 1.0, "buildable": False, "diggable": False},
    {"id": "mud", "name": "Mud", "color": "#5a4630", "pathing": ["ground", "air"], "speed": 0.6, "buildable": False, "diggable": True},
    {"id": "bridge", "name": "Leaf bridge", "color": "#b08a48", "pathing": ["ground", "air"], "speed": 1.0, "buildable": False, "diggable": False},
]
T = {t["id"]: i for i, t in enumerate(TERRAIN_TYPES)}
B36 = "0123456789abcdefghijklmnopqrstuvwxyz"

# --- Player 0's half (world units). Everything is mirrored to player 1. ---------------------------

START = (36.0, 36.0)

# (name, spot, [(resource, amount, x, y)]): the spot is kept clear and buildable for a hive.
EXPANSIONS = [
    ("main", START, [("food", 2000, 18.0, 50.0), ("food", 2000, 24.0, 58.0),
                     ("minerals", 1500, 50.0, 18.0), ("minerals", 1500, 58.0, 24.0)]),
    ("natural", (40.0, 94.0), [("food", 2500, 22.0, 90.0), ("food", 1500, 24.0, 102.0),
                               ("minerals", 2500, 36.0, 110.0)]),
    ("third", (104.0, 34.0), [("food", 2500, 102.0, 16.0), ("minerals", 2500, 116.0, 20.0),
                              ("minerals", 1500, 120.0, 32.0)]),
    ("fourth", (168.0, 30.0), [("minerals", 3000, 178.0, 16.0), ("food", 3000, 186.0, 28.0)]),
    ("gold", (104.0, 106.0), [("food", 4000, 92.0, 116.0), ("minerals", 4000, 116.0, 94.0)]),
]

# (preset id, x, y, respawn seconds or None). Easy camps near the base respawn so a hero can keep
# farming early; bigger camps are one-off map control.
# None = the preset's own respawn (boss presets: 600 s).
CAMPS = [
    ("easy_aphid_farm", 64.0, 62.0, 240),            # farm structure: big food bounty when broken
    ("easy_gnat_cloud", 22.0, 78.0, 240),
    ("easy_spider_eggs", 80.0, 22.0, None),
    ("medium_beetle_ditch", 58.0, 100.0, None),     # guards the natural
    ("medium_carnivorous_garden", 96.0, 54.0, None),  # guards the third
    ("medium_night_lights", 84.0, 84.0, None),      # on the route to the centre bridge; wakes at night
    ("boss_flytrap_behemoth", 124.0, 100.0, None),  # nature guardian of the rich centre patch
    ("hard_hornet_nest", 34.0, 136.0, None),        # route to the west bridge
    ("hard_pitcher_marsh", 44.0, 172.0, None),      # west bridge approach, in the mud
    ("hard_termite_mound", 158.0, 48.0, None),      # guards the fourth
    ("boss_queen_wasp", 138.0, 70.0, None),         # high ground between centre and east bridge
    ("boss_treant_grove", 80.0, 132.0, None),       # stump guardian above the pond stream
    ("medium_rogue_mound", 150.0, 24.0, None),      # behind the fourth
    ("hard_bog", 176.0, 62.0, None),                # east bridge approach, in the mud
    ("medium_honey_cache", 14.0, 152.0, None),      # out-of-the-way food cache
    ("hard_crystal_cache", 108.0, 124.0, None),     # mineral cache near the centre
    # Raid nests (constant pressure: destroy them to stop their raids) and predators.
    ("medium_worm_castings", 42.0, 64.0, None),     # close to the main: early night raids
    ("medium_spore_mound", 110.0, 80.0, None),
    ("medium_parasite_gall", 200.0, 12.0, None),
    ("hard_toad_pond", 52.0, 150.0, None),          # by the pond
    ("hard_mole_hill", 24.0, 190.0, None),
    ("hard_bat_roost", 48.0, 118.0, None),
    ("boss_bird_feeder", 12.0, 12.0, None),         # behind the main: birds until it is torn down
]

# Roaming hunters: (preset, x, y, patrol waypoints). They loop the route while calm.
ROAMERS = [
    ("roam_mantis_pack", 70.0, 40.0, [(100.0, 72.0), (72.0, 96.0)]),
    ("roam_hornet_scouts", 120.0, 58.0, [(128.0, 30.0), (100.0, 84.0)]),
    ("roam_shrew", 30.0, 110.0, [(30.0, 168.0), (62.0, 136.0)]),
]

# A stream from the pond to the creek: its only ford is blocked by a fallen log, so breaking the log
# opens a shortcut between the pond meadow and the west-bridge side.
STREAM = ((64.0, 156.0), (97.0, 146.0))
STREAM_HALF_WIDTH = 2.2
FORD_HALF = 1.6        # world units of ford either side of the stream's midpoint
# Neutral obstacles outside camps (building id, x, y). The first sits in the ford.
OBSTACLES = [
    ("neutral_fallen_log", 80.5, 151.0),
    ("neutral_giant_web", 100.0, 136.0),            # strung beside the cross-creek tunnel mouth
    ("neutral_bramble", 50.0, 128.0),
    ("neutral_boulder", 186.0, 44.0),               # in the gap between the fourth and the creek
    ("neutral_thorn_wall", 118.0, 52.0),
]

# Mercenary camps (building id, x, y).
MERCS = [
    ("neutral_wasp_merc_nest", 70.0, 120.0),
    ("neutral_beetle_merc_den", 136.0, 22.0),
]

# Tunnel pairs: entrance A and B. Each pair is mirrored too, except self-mirrored pairs (B = mirror A).
TUNNELS = [
    ((14.0, 124.0), (126.0, 12.0)),     # along player 0's back edge: natural side <-> third side
    ((96.0, 134.0), None),              # across the river near the centre (B = mirror of A)
]

PONDS = [((64.0, 156.0), 7.0), ((150.0, 108.0), 5.0)]
LEAF_ZONES = [((62.0, 66.0), 9.0), ((84.0, 84.0), 8.0), ((124.0, 100.0), 9.0), ((34.0, 136.0), 10.0),
              ((158.0, 48.0), 8.0), ((100.0, 70.0), 7.0), ((30.0, 160.0), 8.0), ((112.0, 150.0), 6.0)]
MUD_ZONES = [((44.0, 172.0), 7.0), ((138.0, 70.0), 6.0), ((176.0, 60.0), 7.0)]
# High ground (centre, radius, height steps; a smooth ramp falls off over RAMP world units).
PLATEAUS = [(START, 30.0, 8), ((138.0, 70.0), 12.0, 10), ((104.0, 106.0), 14.0, 4), ((168.0, 30.0), 14.0, 5)]
RAMP = 12.0

# River: corner to corner on x + y = SIZE, sine meander; bridges at curve parameters.
RIVER_AMPLITUDE = 10.0
RIVER_HALF_WIDTH = 3.6
BRIDGES = [0.25, 0.5, 0.75]
BRIDGE_HALF = 3.2

# Clearances (world units) the script asserts.
CAMP_SPACING = 14.0
CAMP_FROM_START = 26.0
CAMP_FROM_SPOT = 12.0

DIFF_LEVEL = {"easy": 1, "medium": 2, "hard": 3, "boss": 3}
DIFF_GUARD = {"easy": 6.0, "medium": 7.0, "hard": 8.0, "boss": 9.0}
DIFF_LEASH = {"easy": 14.0, "medium": 16.0, "hard": 18.0, "boss": 20.0}
DOODADS = [("pebble", True), ("acorn", True), ("mushroom", False), ("grass_tuft", False), ("clover", False),
           ("twig", False), ("dry_leaf", False)]


def mirror(p):
    return (SIZE - p[0], SIZE - p[1])


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def river_point(t: float):
    # sin(4 pi t) is odd around t = 0.5, so the curve is symmetric under the 180 degree mirror.
    off = RIVER_AMPLITUDE / math.sqrt(2) * math.sin(4 * math.pi * t)
    return (SIZE * t + off, SIZE * (1 - t) + off)


def load_presets() -> dict:
    out = {}
    for f in sorted((REPO_ROOT / "data" / "neutral" / "camp_presets").glob("*.json")):
        items = json.loads(f.read_text(encoding="utf-8"))
        for p in items if isinstance(items, list) else [items]:
            out[p["id"]] = p
    return out


def load_unit_radii() -> dict:
    out = {}
    for f in sorted((REPO_ROOT / "data").rglob("*.json")):
        if "units" not in f.parts:
            continue
        d = json.loads(f.read_text(encoding="utf-8"))
        for u in d if isinstance(d, list) else [d]:
            out[u["id"]] = float(u.get("collision", {}).get("radius", u.get("radius", 0.5)))
    return out


def load_building_radii() -> dict:
    out = {}
    for f in sorted((REPO_ROOT / "data").rglob("*.json")):
        if "buildings" not in f.parts:
            continue
        d = json.loads(f.read_text(encoding="utf-8"))
        for b in d if isinstance(d, list) else [d]:
            fp = b.get("collision", {}).get("footprint")
            out[b["id"]] = max(fp) / 2.0 if fp else float(b.get("radius", 2.0))
    return out


class Gen:
    def __init__(self, seed: int):
        self.rng = random.Random(seed)
        self.presets = load_presets()
        self.radii = load_unit_radii()
        self.bradii = load_building_radii()
        self.terrain = [[T["ground"]] * W for _ in range(H)]
        self.height = [[0] * (W + 1) for _ in range(H + 1)]
        self.next_id = 1
        self.lists = {k: [] for k in ("resources", "buildings", "units", "creep_camps", "doodads", "regions")}

    def oid(self) -> int:
        i = self.next_id
        self.next_id += 1
        return i

    # --- terrain -------------------------------------------------------------------------------

    def noise(self, spacing: int):
        """Symmetric value noise in [0, 1] per cell (bilinear over a random lattice)."""
        gw = W // spacing + 2
        lattice = [[self.rng.random() for _ in range(gw)] for _ in range(gw)]

        def raw(x, y):
            fx, fy = x / spacing, y / spacing
            x0, y0 = int(fx), int(fy)
            tx, ty = fx - x0, fy - y0
            a = lattice[y0][x0] * (1 - tx) + lattice[y0][x0 + 1] * tx
            b = lattice[y0 + 1][x0] * (1 - tx) + lattice[y0 + 1][x0 + 1] * tx
            return a * (1 - ty) + b * ty

        return [[(raw(x, y) + raw(W - 1 - x, H - 1 - y)) / 2 for x in range(W)] for y in range(H)]

    def cells_in_disc(self, c, r):
        cx0, cx1 = max(0, int((c[0] - r) / CELL)), min(W - 1, int((c[0] + r) / CELL))
        cy0, cy1 = max(0, int((c[1] - r) / CELL)), min(H - 1, int((c[1] + r) / CELL))
        for cy in range(cy0, cy1 + 1):
            for cx in range(cx0, cx1 + 1):
                if dist(((cx + 0.5) * CELL, (cy + 0.5) * CELL), c) <= r:
                    yield cx, cy

    def paint_disc(self, c, r, t, only=None):
        for p in (c, mirror(c)):
            for cx, cy in self.cells_in_disc(p, r):
                if only is None or self.terrain[cy][cx] in only:
                    self.terrain[cy][cx] = t

    def paint_base(self):
        n = self.noise(8)
        fine = self.noise(4)
        for y in range(H):
            for x in range(W):
                v = n[y][x] * 0.7 + fine[y][x] * 0.3
                self.terrain[y][x] = T["moss"] if v > 0.62 else T["dirt"] if v < 0.3 else T["ground"]

    def paint_river(self):
        steps = 1200
        banks = RIVER_HALF_WIDTH + 2.2
        water, mud = set(), set()
        for i in range(steps + 1):
            p = river_point(i / steps)
            for cell in self.cells_in_disc(p, banks):
                (water if dist(((cell[0] + 0.5) * CELL, (cell[1] + 0.5) * CELL), p) <= RIVER_HALF_WIDTH else mud).add(cell)
        for cx, cy in mud - water:
            self.terrain[cy][cx] = T["mud"]
        for cx, cy in water:
            self.terrain[cy][cx] = T["water"]
        for tb in BRIDGES:
            c = river_point(tb)
            a = river_point(tb - 0.002)
            b = river_point(tb + 0.002)
            along = ((b[0] - a[0]), (b[1] - a[1]))
            ln = math.hypot(*along)
            along = (along[0] / ln, along[1] / ln)
            for cx, cy in self.cells_in_disc(c, banks + 3.0):
                d = ((cx + 0.5) * CELL - c[0], (cy + 0.5) * CELL - c[1])
                if abs(d[0] * along[0] + d[1] * along[1]) <= BRIDGE_HALF:
                    if self.terrain[cy][cx] in (T["water"], T["mud"]):
                        self.terrain[cy][cx] = T["bridge"]

    def paint_features(self):
        for c, r in LEAF_ZONES:
            self.paint_disc(c, r, T["leaves"], only={T["ground"], T["moss"], T["dirt"], T["sand"]})
        for c, r in MUD_ZONES:
            self.paint_disc(c, r, T["mud"], only={T["ground"], T["moss"], T["dirt"], T["sand"], T["leaves"]})
        for c, r in PONDS:
            self.paint_disc(c, r + 3.5, T["sand"], only={T["ground"], T["moss"], T["dirt"], T["leaves"]})
            self.paint_disc(c, r + 1.5, T["mud"], only={T["ground"], T["moss"], T["dirt"], T["sand"], T["leaves"]})
            self.paint_disc(c, r, T["water"])
        for c, r, _h in PLATEAUS:
            # Rock rim marks the high-ground edge.
            for cx, cy in self.cells_in_disc(c, r + 1.0):
                d = dist(((cx + 0.5) * CELL, (cy + 0.5) * CELL), c)
                if d > r - 1.0 and self.rng.random() < 0.55:
                    for x, y in ((cx, cy), (W - 1 - cx, H - 1 - cy)):
                        if self.terrain[y][x] in (T["ground"], T["moss"], T["sand"], T["dirt"]):
                            self.terrain[y][x] = T["rock"]
        # Building spots and tunnel mouths stay plain, buildable dirt.
        for _name, spot, _res in EXPANSIONS:
            self.paint_disc(spot, 9.0, T["dirt"])
        for (a, b) in TUNNELS:
            for p in (a, b or mirror(a)):
                self.paint_disc(p, 3.0, T["dirt"])

    def paint_stream(self):
        a, b = STREAM
        ln = dist(a, b)
        u = ((b[0] - a[0]) / ln, (b[1] - a[1]) / ln)
        for y in range(H):
            for x in range(W):
                p = ((x + 0.5) * CELL, (y + 0.5) * CELL)
                d = (p[0] - a[0], p[1] - a[1])
                t = d[0] * u[0] + d[1] * u[1]
                if not 0 <= t <= ln:
                    continue
                if abs(d[0] * u[1] - d[1] * u[0]) > STREAM_HALF_WIDTH:
                    continue
                ford = abs(t - ln / 2) <= FORD_HALF + CELL / 2
                for cx, cy in ((x, y), (W - 1 - x, H - 1 - y)):
                    self.terrain[cy][cx] = T["mud"] if ford else T["water"]
        for _bid, x, y in MERCS:
            self.paint_disc((x, y), 4.0, T["dirt"])

    def paint_heights(self):
        n = self.noise(6)
        for vy in range(H + 1):
            for vx in range(W + 1):
                p = (vx * CELL, vy * CELL)
                cy, cx = min(vy, H - 1), min(vx, W - 1)
                h = int(round((n[cy][cx] - 0.5) * 4))
                for c, r, steps in PLATEAUS:
                    for q in (c, mirror(c)):
                        d = dist(p, q)
                        if d <= r:
                            h = max(h, steps)
                        elif d < r + RAMP:
                            s = 1 - (d - r) / RAMP
                            h = max(h, int(round(steps * s * s * (3 - 2 * s))))
                # River and pond beds sit low.
                self.height[vy][vx] = h
        for y in range(H):
            for x in range(W):
                if self.terrain[y][x] == T["water"]:
                    for vy, vx in ((y, x), (y + 1, x), (y, x + 1), (y + 1, x + 1)):
                        self.height[vy][vx] = min(self.height[vy][vx], -4)
        # Exact symmetry for heights (vertex grid mirrors onto itself).
        for vy in range(H + 1):
            for vx in range(W + 1):
                my, mx = H - vy, W - vx
                if (vy, vx) < (my, mx):
                    self.height[my][mx] = self.height[vy][vx]

    # --- objects -------------------------------------------------------------------------------

    def add(self, list_name, obj):
        obj = {"id": self.oid(), **obj}
        self.lists[list_name].append(obj)
        return obj["id"]

    def place_objects(self):
        for side in (0, 1):
            f = (lambda p: p) if side == 0 else mirror
            for _name, _spot, res in EXPANSIONS:
                for r, amount, x, y in res:
                    p = f((x, y))
                    self.add("resources", {"resource": r, "amount": amount, "x": p[0], "y": p[1]})
        tid = 1
        for side in (0, 1):
            f = (lambda p: p) if side == 0 else mirror
            for a, b in TUNNELS:
                if b is None and side == 1:
                    continue
                pa, pb = f(a), f(b) if b is not None else mirror(a)
                ia, ib = self.next_id, self.next_id + 1
                self.add("buildings", {"building": "neutral_burrow_entrance", "owner": -1, "x": pa[0], "y": pa[1],
                                       "tunnel_id": tid, "linked_to": ib})
                self.add("buildings", {"building": "neutral_burrow_entrance", "owner": -1, "x": pb[0], "y": pb[1],
                                       "tunnel_id": tid, "linked_to": ia})
                tid += 1
            for bid, x, y in MERCS + OBSTACLES:
                p = f((x, y))
                self.add("buildings", {"building": bid, "owner": -1, "x": p[0], "y": p[1]})
        for side in (0, 1):
            f = (lambda p: p) if side == 0 else mirror
            for preset_id, x, y, respawn, route in [c + (None,) for c in CAMPS] + [(r, x, y, None, wp) for r, x, y, wp in ROAMERS]:
                preset = self.presets[preset_id]
                diff = preset["difficulty"]
                c = f((x, y))
                camp = {"name": preset["name"], "x": c[0], "y": c[1],
                        "guard_radius": preset.get("guard_radius", DIFF_GUARD[diff]),
                        "level": DIFF_LEVEL[diff], "difficulty": diff, "hero_level": preset["hero_level"],
                        "preset": preset_id, "leash_radius": preset.get("leash_radius", DIFF_LEASH[diff])}
                respawn = respawn if respawn is not None else preset.get("respawn")
                if route:
                    camp["patrol"] = [{"x": q[0], "y": q[1]} for q in (f(p) for p in route)]
                if preset.get("hunt"):
                    camp["hunt"] = True
                if respawn:
                    camp["respawn"] = float(respawn)
                camp_id = self.add("creep_camps", camp)
                units = preset["units"]
                structures = preset.get("structures", [])
                # Structures (nests, mounds, caches) take the centre; creeps ring around them.
                for sid in structures:
                    self.add("buildings", {"building": sid, "owner": -1, "x": c[0], "y": c[1], "camp": camp_id})
                core = max([self.bradii[s] for s in structures], default=0.0)
                ring = max(1.0 + 1.6 * max(self.radii[u] for u in units) + 0.3 * len(units),
                           core + max(self.radii[u] for u in units) + 1.0)
                # The biggest creep sits in the middle when there are three or more and no structure.
                order = sorted(range(len(units)), key=lambda i: -self.radii[units[i]])
                first = order[0] if len(units) >= 3 and not structures else None
                rest = [i for i in order if i != first]
                turn = 0.0 if side == 0 else math.pi
                for k, i in enumerate(order):
                    if i == first:
                        pos, facing = c, (225.0 if side == 0 else 45.0)
                    else:
                        j = rest.index(i)
                        a = turn + 2 * math.pi * j / len(rest)
                        pos = (c[0] + ring * math.cos(a), c[1] + ring * math.sin(a))
                        facing = math.degrees(a + math.pi) % 360
                    self.add("units", {"unit": units[i], "owner": -1, "x": round(pos[0], 1), "y": round(pos[1], 1),
                                       "facing": round(facing, 1), "camp": camp_id})

    def place_doodads(self, per_side: int = 110):
        taken = [(o["x"], o["y"]) for k in ("resources", "buildings", "units", "creep_camps") for o in self.lists[k]]
        taken += [START, mirror(START)] + [s for _n, s, _r in EXPANSIONS] + [mirror(s) for _n, s, _r in EXPANSIONS]
        placed = []
        tries = 0
        while len(placed) < per_side and tries < per_side * 40:
            tries += 1
            p = (round(4 + self.rng.random() * (SIZE - 8), 1), round(4 + self.rng.random() * (SIZE - 8), 1))
            if p[0] + p[1] >= SIZE - 6:   # player 0's half; player 1 gets the mirror
                continue
            cell = self.terrain[int(p[1] / CELL)][int(p[0] / CELL)]
            if cell in (T["water"], T["bridge"]):
                continue
            if any(dist(p, q) < 6.0 for q in taken + placed):
                continue
            placed.append(p)
        for side in (0, 1):
            rng = random.Random(len(placed))   # same look on both halves
            for p in placed:
                kind, blocking = DOODADS[int(rng.random() * len(DOODADS))]
                facing = float(int(rng.random() * 24) * 15)
                scale = round(0.7 + rng.random() * 0.8, 1)
                q = p if side == 0 else (round(SIZE - p[0], 1), round(SIZE - p[1], 1))
                d = {"doodad": kind, "x": q[0], "y": q[1], "facing": facing, "scale": scale}
                # Only big pebbles and acorns away from routes block pathing.
                if blocking and scale >= 1.3 and p[0] + p[1] < 120:
                    d["blocking"] = True
                self.add("doodads", d)

    def place_regions(self):
        for name, c, s in (("center", (SIZE / 2, SIZE / 2), 24.0), ("west_bridge", river_point(0.25), 16.0),
                           ("east_bridge", river_point(0.75), 16.0)):
            self.add("regions", {"name": name, "x": round(c[0] - s / 2, 1), "y": round(c[1] - s / 2, 1), "w": s, "h": s})

    # --- checks --------------------------------------------------------------------------------

    def ground(self, p) -> bool:
        cx, cy = min(int(p[0] / CELL), W - 1), min(int(p[1] / CELL), H - 1)
        return "ground" in TERRAIN_TYPES[self.terrain[cy][cx]]["pathing"]

    def check(self, doc):
        errors = []
        for y in range(H):
            for x in range(W):
                if self.terrain[y][x] != self.terrain[H - 1 - y][W - 1 - x]:
                    errors.append(f"terrain not symmetric at {x},{y}")
                    break
        camps = doc["creep_camps"]
        for i, a in enumerate(camps):
            pa = (a["x"], a["y"])
            for b in camps[i + 1:]:
                if dist(pa, (b["x"], b["y"])) < CAMP_SPACING:
                    errors.append(f"camps {a['id']} and {b['id']} are closer than {CAMP_SPACING}")
            for s in (START, mirror(START)):
                if dist(pa, s) < CAMP_FROM_START:
                    errors.append(f"camp {a['id']} is too close to a start")
            for _n, spot, _r in EXPANSIONS:
                for s in (spot, mirror(spot)):
                    if dist(pa, s) < CAMP_FROM_SPOT:
                        errors.append(f"camp {a['id']} sits on an expansion spot")
        for c in doc["creep_camps"]:
            for wp in c.get("patrol", []):
                if not self.ground((wp["x"], wp["y"])):
                    errors.append(f"camp {c['id']} patrol waypoint ({wp['x']}, {wp['y']}) is not walkable")
        for k in ("resources", "buildings", "units", "creep_camps"):
            for o in doc[k]:
                if not self.ground((o["x"], o["y"])):
                    errors.append(f"{k} {o['id']} is not on walkable ground")
        # Every ground object must be reachable on foot from both starts (bridges, no tunnels).
        for s in (START, mirror(START)):
            seen = self.flood(s)
            for k in ("resources", "buildings", "units", "creep_camps"):
                for o in doc[k]:
                    if (min(int(o["x"] / CELL), W - 1), min(int(o["y"] / CELL), H - 1)) not in seen:
                        errors.append(f"{k} {o['id']} unreachable from {s}")
        return errors

    def flood(self, start):
        s = (int(start[0] / CELL), int(start[1] / CELL))
        seen = {s}
        q = deque([s])
        while q:
            x, y = q.popleft()
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= nx < W and 0 <= ny < H and (nx, ny) not in seen \
                        and "ground" in TERRAIN_TYPES[self.terrain[ny][nx]]["pathing"]:
                    seen.add((nx, ny))
                    q.append((nx, ny))
        return seen

    # --- output --------------------------------------------------------------------------------

    def build(self) -> dict:
        self.paint_base()
        self.paint_features()
        self.paint_stream()
        self.paint_river()
        self.paint_heights()
        self.place_objects()
        self.place_doodads()
        self.place_regions()
        doc = {
            "format": 1, "id": "grand_meadow", "name": "Grand Meadow",
            "description": "A big 1v1 meadow split by a meandering creek. Three leaf bridges and two burrow "
                           "networks link the halves; naturals, flank thirds, far fourths and a rich centre "
                           "patch are guarded by camps from aphid herds to an Ancient Rhino Beetle. "
                           "Generated by tools/gen_grand_meadow.py.",
            "author": "Bug Wars team", "players": 2, "width": W, "height": H, "cell_size": CELL, "height_scale": 0.1,
            "terrain_types": TERRAIN_TYPES,
            "terrain": ["".join(B36[c] for c in row) for row in self.terrain],
            "heights": self.height,
            "start_locations": [{"player": 0, "x": START[0], "y": START[1]},
                                {"player": 1, "x": mirror(START)[0], "y": mirror(START)[1]}],
        }
        doc.update(self.lists)
        doc["triggers"] = [{
            "id": "rhino_warning", "name": "Warn when the centre is entered", "enabled": True,
            "event": {"type": "unit_enters_region", "region": "center"},
            "conditions": [{"type": "owner_is_player", "player": 0}],
            "actions": [{"type": "show_message", "text": "The creek is guarded on both banks...", "seconds": 4}],
        }]
        return doc


MAP_LINE_WIDTH = 160


def dumps(doc: dict) -> str:
    """The map editor's layout (editor/core/json_io.gd STYLE_MAP), so saving the map in the editor
    without changes reproduces this file byte for byte."""
    return _write(doc, 0) + "\n"


def _write(v, depth: int) -> str:
    pad = "  " * depth
    if isinstance(v, list):
        if not v:
            return "[]"
        line = _one_line(v)
        if all(isinstance(i, (int, float)) and not isinstance(i, bool) for i in v) or len(pad) + len(line) <= MAP_LINE_WIDTH:
            return line
        return "[\n" + ",\n".join(pad + "  " + _write(i, depth + 1) for i in v) + "\n" + pad + "]"
    if isinstance(v, dict):
        if not v:
            return "{}"
        if depth > 0:
            line = _one_line(v)
            if len(pad) + len(line) <= MAP_LINE_WIDTH:
                return line
        return "{\n" + ",\n".join(f"{pad}  {_quote(str(k))}: {_write(x, depth + 1)}" for k, x in v.items()) + "\n" + pad + "}"
    return _scalar(v)


def _one_line(v) -> str:
    if isinstance(v, list):
        return "[" + ", ".join(_one_line(i) for i in v) + "]"
    if isinstance(v, dict):
        return "{" + ", ".join(f"{_quote(str(k))}: {_one_line(x)}" for k, x in v.items()) + "}" if v else "{}"
    return _scalar(v)


def _scalar(v) -> str:
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(v)
    return _quote(str(v))


def _quote(s: str) -> str:
    out = ['"']
    for c in s:
        out.append({'"': '\\"', "\\": "\\\\", "\n": "\\n", "\r": "\\r", "\t": "\\t"}.get(c)
                   or (f"\\u{ord(c):04x}" if ord(c) < 0x20 else c))
    out.append('"')
    return "".join(out)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--seed", type=int, default=DEFAULT_SEED)
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT)
    ap.add_argument("--check", action="store_true", help="exit 1 if the file on disk is not what this seed generates")
    args = ap.parse_args(argv)
    gen = Gen(args.seed)
    doc = gen.build()
    errors = gen.check(doc)
    for e in errors:
        print("error:", e, file=sys.stderr)
    if errors:
        return 1
    text = dumps(doc)
    if args.check:
        same = args.out.exists() and args.out.read_text(encoding="utf-8") == text
        print("up to date" if same else f"{args.out} differs from seed {args.seed}; rerun without --check")
        return 0 if same else 1
    args.out.write_text(text, encoding="utf-8")
    counts = {k: len(doc[k]) for k in ("resources", "buildings", "units", "creep_camps", "doodads")}
    print(f"wrote {args.out.relative_to(REPO_ROOT) if args.out.is_relative_to(REPO_ROOT) else args.out}: "
          f"{W}x{H} cells, {counts}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
