"""Terrain field for the expansion maps (tools/gen_expansion_map.py). Stdlib only.

Reuses the symmetric Grid from cave_carve.py (shapes authored once in base 0's
frame, stamped once per symmetry element) and adds open-air features: high
ground plateaus ringed by cliffs with ramps, ridges, rivers with bridges, and
blocked cells under blocking props. Codes are indices into TERRAIN_TYPES.
"""

from __future__ import annotations

import math

from cave_carve import Grid, _seg_dist

CLIFF, GROUND, DIRT, MUD, WATER, ROCK, BRIDGE, MOSS, LEAVES, SAND = range(10)
# Ground layers used only by the biome maps (tools/gen_biome_map.py), appended so old maps keep their codes.
GRASS, DRY, CRACKED, GRAVEL, SCORCHED = range(10, 15)
EXTRA_LAYERS = ["grass", "dry_earth", "cracked_earth", "gravel", "scorched"]
WALK = {GROUND, DIRT, MUD, ROCK, BRIDGE, MOSS, LEAVES, SAND, GRASS, DRY, CRACKED, GRAVEL, SCORCHED}
HIGH = 14       # height steps of one high-ground level (sim/vision.gd LEVEL_HEIGHT = 1.0 world unit)
CLIFF_BAND = 1.8
RAMP_LEN = 5.0

TERRAIN_TYPES = [
    {"id": "cliff", "name": "Cliff", "color": "#5d5a55", "pathing": ["air"], "speed": 1.0, "buildable": False,
     "diggable": False, "liquid": False},
    {"id": "ground", "name": "Ground", "color": "#6b8a3a", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": True},
    {"id": "dirt", "name": "Dirt", "color": "#8a6a43", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": True},
    {"id": "mud", "name": "Mud", "color": "#5a4630", "pathing": ["ground", "air"], "speed": 0.6, "buildable": False, "diggable": True},
    {"id": "water", "name": "Water", "color": "#3f6f9a", "pathing": ["air"], "speed": 1.0, "buildable": False, "diggable": False},
    {"id": "rock", "name": "Rock", "color": "#7d7a76", "pathing": ["ground", "air"], "speed": 1.0, "buildable": True, "diggable": False},
    {"id": "bridge", "name": "Leaf bridge", "color": "#b08a48", "pathing": ["ground", "air"], "speed": 1.0, "buildable": False, "diggable": False},
    {"id": "moss", "name": "Moss", "color": "#4f7a35", "pathing": ["ground", "air"], "speed": 0.9, "buildable": True, "diggable": True},
    {"id": "leaves", "name": "Leaf litter", "color": "#a8732a", "pathing": ["ground", "air"], "speed": 0.8, "buildable": False, "diggable": True},
    {"id": "sand", "name": "Sand", "color": "#c9b27a", "pathing": ["ground", "air"], "speed": 0.85, "buildable": True, "diggable": True},
]


class Field(Grid):
    def __init__(self, w: int, h: int, group: str, seed: int):
        super().__init__(w, h, group, seed)
        self.cells = [GROUND] * (w * h)
        self.elev = [0] * (w * h)
        self.blocked = [False] * (w * h)

    def ground(self, x: int, y: int) -> bool:
        return 0 <= x < self.w and 0 <= y < self.h and self.cells[y * self.w + x] in WALK \
            and not self.blocked[y * self.w + x]

    def pt(self, m, p):
        return self.apply(m, p[0], p[1])

    def _cells_near(self, cx: float, cy: float, r: float):
        for y in range(max(0, int(cy - r) - 1), min(self.h, int(cy + r) + 2)):
            for x in range(max(0, int(cx - r) - 1), min(self.w, int(cx + r) + 2)):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if d <= r:
                    yield x, y, d

    # --- ground cover ---
    def paint_cover(self) -> None:
        """Symmetric noise patches of moss, dirt and leaf litter on plain ground."""
        for y in range(self.h):
            for x in range(self.w):
                if self.cells[y * self.w + x] != GROUND:
                    continue
                # int() truncates toward zero, so the coarse bins stay symmetric about the centre.
                n = self.noise(int((2 * x + 1 - self.w) / 9) * 9, int((2 * y + 1 - self.h) / 9) * 9, 11)
                fine = self.cell_noise(x, y, 12)
                if n < 0.22:
                    self.cells[y * self.w + x] = MOSS
                elif n > 0.86:
                    self.cells[y * self.w + x] = LEAVES if fine < 0.5 else DIRT

    # --- features (authored in base 0's frame, stamped by symmetry) ---
    def plateau(self, c, r: float, ramps: list, level: int = 1) -> None:
        """High ground disc ringed by a cliff band, open where each ramp (angle deg, width cells) runs down.
        Two passes (cliffs, then ramps) so overlapping copies cannot overwrite each other unevenly."""
        hi = HIGH * level
        copies = [(self.pt(m, c), [(math.radians(self.turn(m, a)), wd) for a, wd in ramps]) for m in self.g]
        for (cx, cy), _dirs in copies:
            for x, y, d in self._cells_near(cx, cy, r + CLIFF_BAND):
                i = y * self.w + x
                if d <= r:
                    self.elev[i] = max(self.elev[i], hi)
                else:
                    self.cells[i] = CLIFF
                    self.elev[i] = max(self.elev[i], hi + 4)
        for (cx, cy), dirs in copies:
            for x, y, d in self._cells_near(cx, cy, r + RAMP_LEN):
                if d <= r:
                    continue
                ang = math.atan2(y + 0.5 - cy, x + 0.5 - cx)
                if any(abs(d * math.sin(ang - a)) <= wd / 2 + 1e-6 and math.cos(ang - a) > 1e-6 for a, wd in dirs):
                    i = y * self.w + x
                    self.cells[i] = DIRT
                    self.elev[i] = int(round(hi * (1 - (d - r) / RAMP_LEN)))

    def ridge(self, pts: list, half: float = 1.3, rise: int = 18) -> None:
        self._path(pts, half, CLIFF, rise)

    def river(self, pts: list, half: float = 2.4) -> None:
        self._path(pts, half + 1.6, SAND, None, only=WALK - {BRIDGE})
        self._path(pts, half, WATER, -8)

    def bridge(self, a, b, half: float = 2.2) -> None:
        self._path([a, b], half, BRIDGE, 0, only={WATER, SAND})

    def ground_path(self, pts: list, half: float, code: int = DIRT) -> None:
        """A lane of plain ground (e.g. through a ridge)."""
        self._path(pts, half, code, None, only={CLIFF, MOSS, LEAVES, GROUND})

    def _path(self, pts: list, half: float, code: int, elev, only=None) -> None:
        for m in self.g:
            q = [self.pt(m, p) for p in pts]
            for a, b in zip(q, q[1:]):
                for y in range(max(0, int(min(a[1], b[1]) - half) - 1), min(self.h, int(max(a[1], b[1]) + half) + 2)):
                    for x in range(max(0, int(min(a[0], b[0]) - half) - 1), min(self.w, int(max(a[0], b[0]) + half) + 2)):
                        if _seg_dist(x + 0.5, y + 0.5, a, b) > half:
                            continue
                        i = y * self.w + x
                        if only is not None and self.cells[i] not in only:
                            continue
                        self.cells[i] = code
                        if elev is not None:
                            self.elev[i] = elev if elev <= 0 else max(self.elev[i], elev)

    def clear_disc(self, c, r: float, code: int = DIRT) -> None:
        """A site's colony ring and node patch: walkable, flat at its own level."""
        for m in self.g:
            cx, cy = self.pt(m, c)
            base = self.elev[min(self.h - 1, int(cy)) * self.w + min(self.w - 1, int(cx))]
            for x, y, d in self._cells_near(cx, cy, r):
                i = y * self.w + x
                if self.cells[i] not in WALK or self.cells[i] in (MUD, LEAVES, BRIDGE):
                    self.cells[i] = code if d < r * 0.6 else GROUND
                self.elev[i] = base

    def block(self, x: float, y: float, r: float) -> None:
        for cx, cy, _d in self._cells_near(x, y, r):
            self.blocked[cy * self.w + cx] = True

    def edge_wall(self, margin: int = 1) -> None:
        for y in range(self.h):
            for x in range(self.w):
                if min(x, y, self.w - 1 - x, self.h - 1 - y) < margin:
                    self.cells[y * self.w + x] = CLIFF
                    self.elev[y * self.w + x] = HIGH + 6

    # --- output ---
    def heights(self) -> list:
        out = []
        for vy in range(self.h + 1):
            row = []
            for vx in range(self.w + 1):
                near = [self.elev[y * self.w + x] for x in (vx - 1, vx) for y in (vy - 1, vy)
                        if 0 <= x < self.w and 0 <= y < self.h]
                n = self.noise(2 * vx - self.w, 2 * vy - self.h, 5)
                row.append(int(round(sum(near) / len(near) + (n - 0.5) * 2)))
            out.append(row)
        return out

    def rows(self) -> list:
        b36 = "0123456789abcdefghijklmnopqrstuvwxyz"
        return ["".join(b36[self.cells[y * self.w + x]] for x in range(self.w)) for y in range(self.h)]
