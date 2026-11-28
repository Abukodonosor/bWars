"""Grid carving for the underground maps (tools/gen_cave_map.py). Stdlib only.

Every feature is authored once, in the frame of base 0, and stamped once per
element of a symmetry group. The groups only use 2x2 matrices with 0/+-1
entries about the map centre (180 and 90 degree turns, axis and diagonal
mirrors), which map cell centres onto cell centres exactly, so the carved grid
is exactly symmetric and every base is the same base.
"""

from __future__ import annotations

import math

WALL, FLOOR, PACKED, MUD, WATER, CHASM, BRIDGE = range(7)
GROUND = {FLOOR, PACKED, MUD, BRIDGE}

# Matrices act on offsets from the map centre (x east, y south).
I, R90, R180, R270 = (1, 0, 0, 1), (0, -1, 1, 0), (-1, 0, 0, -1), (0, 1, -1, 0)
FX, FY, DG, AD = (-1, 0, 0, 1), (1, 0, 0, -1), (0, 1, 1, 0), (0, -1, -1, 0)


def _mul(a, b):
    return (a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3],
            a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3])


# Element k maps base 0 to base k; ordered so the bases go round the map.
GROUPS = {
    "c2": [I, R180],
    "c4": [I, R90, R180, R270],
    "v4": [I, FX, R180, FY],
    "d4": [I, DG, R90, _mul(R90, DG), R180, _mul(R180, DG), R270, _mul(R270, DG)],
}


class Grid:
    def __init__(self, w: int, h: int, group: str, seed: int):
        self.w, self.h, self.seed = w, h, seed
        self.g = GROUPS[group]
        self.cells = [WALL] * (w * h)

    # --- symmetry ---
    def apply(self, m, x: float, y: float) -> tuple[float, float]:
        dx, dy = x - self.w / 2, y - self.h / 2
        return self.w / 2 + m[0] * dx + m[1] * dy, self.h / 2 + m[2] * dx + m[3] * dy

    def turn(self, m, facing: float) -> float:
        a = math.radians(facing)
        c, s = math.cos(a), math.sin(a)
        return round(math.degrees(math.atan2(m[2] * c + m[3] * s, m[0] * c + m[1] * s)) % 360.0, 1) % 360.0

    def noise(self, x: int, y: int, salt: int = 0) -> float:
        """Hash of the cell's orbit, so the noise is symmetric too (x, y in doubled offsets)."""
        key = min(((m[0] * x + m[1] * y), (m[2] * x + m[3] * y)) for m in self.g)
        v = (key[0] * 73856093) ^ (key[1] * 19349663) ^ ((self.seed + salt) * 83492791)
        v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
        return (v ^ (v >> 16)) / 4294967296.0

    def cell_noise(self, cx: int, cy: int, salt: int = 0) -> float:
        return self.noise(2 * cx + 1 - self.w, 2 * cy + 1 - self.h, salt)

    def canonical(self, cx: int, cy: int) -> bool:
        """True for one cell of each orbit (where per-orbit things like doodads are placed)."""
        x, y = 2 * cx + 1 - self.w, 2 * cy + 1 - self.h
        return (x, y) == min(((m[0] * x + m[1] * y), (m[2] * x + m[3] * y)) for m in self.g)

    # --- raster ---
    def get(self, x: int, y: int) -> int:
        return self.cells[y * self.w + x] if 0 <= x < self.w and 0 <= y < self.h else WALL

    def stamp(self, shape: tuple, value: int) -> None:
        for m in self.g:
            self._raster(self._move(shape, m), value)

    def _move(self, shape: tuple, m) -> tuple:
        kind = shape[0]
        if kind == "path":
            return ("path", [self.apply(m, x, y) for x, y in shape[1]], shape[2])
        x, y = self.apply(m, shape[1], shape[2])
        return (kind, x, y) + tuple(shape[3:])

    def _raster(self, shape: tuple, value: int) -> None:
        if shape[0] == "path":
            pts, r = shape[1], shape[2]
            for a, b in zip(pts, pts[1:]):
                self._fill(min(a[0], b[0]) - r, min(a[1], b[1]) - r, max(a[0], b[0]) + r, max(a[1], b[1]) + r,
                           lambda px, py, a=a, b=b: _seg_dist(px, py, a, b) <= r, value)
            return
        _, x, y, r0 = shape[:4]
        r1 = shape[4] if len(shape) > 4 else None
        if r1 is None:
            test = lambda px, py: (px - x) ** 2 + (py - y) ** 2 <= r0 * r0
            r = r0
        else:  # ring: r0 inner, r1 outer
            test = lambda px, py: r0 * r0 <= (px - x) ** 2 + (py - y) ** 2 <= r1 * r1
            r = r1
        self._fill(x - r, y - r, x + r, y + r, test, value)

    def _fill(self, x0, y0, x1, y1, test, value) -> None:
        for cy in range(max(0, int(y0) - 1), min(self.h, int(y1) + 2)):
            for cx in range(max(0, int(x0) - 1), min(self.w, int(x1) + 2)):
                if test(cx + 0.5, cy + 0.5):
                    self.cells[cy * self.w + cx] = value

    # --- shaping ---
    def roughen(self, chance: float) -> None:
        """Opens wall cells next to floor by noise, then one cellular-automaton pass.
        Opening only, so carved widths and links survive."""
        n8 = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
        for salt, rule in ((1, "noise"), (2, "ca")):
            out = list(self.cells)
            for cy in range(2, self.h - 2):
                for cx in range(2, self.w - 2):
                    if self.cells[cy * self.w + cx] != WALL:
                        continue
                    near = [self.get(cx + dx, cy + dy) for dx, dy in n8]
                    if rule == "noise" and FLOOR in (near[1], near[3], near[4], near[6]) \
                            and self.cell_noise(cx, cy, salt) < chance:
                        out[cy * self.w + cx] = FLOOR
                    elif rule == "ca" and sum(v == FLOOR for v in near) >= 5:
                        out[cy * self.w + cx] = FLOOR
            self.cells = out

    def ground(self, x: int, y: int) -> bool:
        return self.get(x, y) in GROUND

    def wide(self, x: int, y: int) -> bool:
        """Centre of a 3x3 block of ground: a big unit fits here."""
        return all(self.ground(x + dx, y + dy) for dy in (-1, 0, 1) for dx in (-1, 0, 1))

    def enforce_width(self) -> int:
        """tunnel_width check: ground no 3x3 block covers is a sliver only small units fit; wall it off."""
        cover = [False] * (self.w * self.h)
        for cy in range(self.h):
            for cx in range(self.w):
                if self.wide(cx, cy):
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            cover[(cy + dy) * self.w + cx + dx] = True
        n = 0
        for i, v in enumerate(self.cells):
            if v in GROUND and not cover[i]:
                self.cells[i] = WALL
                n += 1
        return n

    def distances(self, sx: int, sy: int, big: bool) -> dict:
        """BFS steps over ground (big: over 3x3 block centres, 8 ways, so a 3-wide
        corridor on a diagonal counts; a big unit only grazes the corner cells)."""
        ok = self.wide if big else self.ground
        steps = ((1, 0), (-1, 0), (0, 1), (0, -1)) + (((1, 1), (1, -1), (-1, 1), (-1, -1)) if big else ())
        dist = {(sx, sy): 0} if ok(sx, sy) else {}
        todo, i = list(dist), 0
        while i < len(todo):
            x, y = todo[i]
            i += 1
            for nx, ny in ((x + dx, y + dy) for dx, dy in steps):
                if (nx, ny) not in dist and ok(nx, ny):
                    dist[(nx, ny)] = dist[(x, y)] + 1
                    todo.append((nx, ny))
        return dist

    def drop_unreachable(self, sx: int, sy: int) -> None:
        keep = self.distances(sx, sy, False)
        for cy in range(self.h):
            for cx in range(self.w):
                if self.ground(cx, cy) and (cx, cy) not in keep:
                    self.cells[cy * self.w + cx] = WALL


def _seg_dist(px, py, a, b) -> float:
    ax, ay, bx, by = a[0], a[1], b[0], b[1]
    vx, vy = bx - ax, by - ay
    t = 0.0 if vx == vy == 0 else max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / (vx * vx + vy * vy)))
    return math.hypot(px - ax - t * vx, py - ay - t * vy)


def wind(rng, a, b, amp: float, steps: int = 6) -> list:
    """A winding polyline from a to b: interior points pushed sideways by up to amp cells."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / ln, dx / ln
    pts = [a]
    for i in range(1, steps):
        t, off = i / steps, rng.uniform(-amp, amp) * math.sin(math.pi * i / steps)
        pts.append((a[0] + dx * t + nx * off, a[1] + dy * t + ny * off))
    return pts + [b]
