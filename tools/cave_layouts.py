"""Theme layouts for tools/gen_cave_map.py: what to carve for base 0.

A layout returns a plan in cells, in base 0's frame; cave_carve stamps every
shape once per symmetry element, so the other bases are exact copies.
plan = {start, layers [(cell code, shape)] in paint order, res [(kind, amount, x, y)],
        doodads [(kind, x, y, scale)], burrows [((x, y), (x, y))]}
Shapes: ("disc", x, y, r), ("ring", x, y, r_in, r_out), ("path", points, r).
A path radius of 1.8 cells carves a tunnel 3 cells wide even on a diagonal: the narrowest a big
unit may squeeze through (the generator's tunnel_width check holds it to that).
"""

from __future__ import annotations

import math

from cave_carve import WALL, FLOOR, PACKED, MUD, WATER, CHASM, BRIDGE, wind

CHOKE, LANE, WIDE = 1.8, 2.4, 3.0


def _snap(p):
    """Cell centre: symmetry maps cell centres onto cell centres exactly."""
    return (round(p[0] - 0.5) + 0.5, round(p[1] - 0.5) + 0.5)


class Kit:
    """Base-0 frame helpers shared by the layouts."""

    def __init__(self, sp: dict, rng):
        self.sp, self.rng = sp, rng
        self.w, self.h = sp["width"], sp["height"]
        self.c = (self.w / 2, self.h / 2)
        self.step = 2 * math.pi / sp["players"]
        self.plan = {"layers": [], "res": [], "doodads": [], "burrows": []}

    def pol(self, r: float, a: float):
        return (self.c[0] + r * math.cos(a), self.c[1] + r * math.sin(a))

    def local(self, base, out, u: float, v: float):
        """Point u cells away from the map centre and v cells sideways of `base`."""
        return _snap((base[0] + out[0] * u - out[1] * v, base[1] + out[1] * u + out[0] * v))

    def add(self, code: int, shape: tuple) -> None:
        self.plan["layers"].append((code, shape))

    def tunnel(self, a, b, r: float, amp: float, choke: bool = False) -> None:
        pts = wind(self.rng, a, b, amp)
        if not choke:
            self.add(FLOOR, ("path", pts, r))
            return
        k = len(pts) // 2
        self.add(FLOOR, ("path", pts[:k + 1], r))
        self.add(FLOOR, ("path", pts[k:k + 2], CHOKE))
        self.add(FLOOR, ("path", pts[k + 1:], r))

    def res(self, kind: str, amount: int, p) -> None:
        self.plan["res"].append((kind, amount) + _snap(p))

    def doodad(self, kind: str, p, scale: float = 1.0) -> None:
        self.plan["doodads"].append((kind,) + _snap(p) + (scale,))

    def base(self, b, rb: float) -> tuple:
        """Home chamber with packed floor and the standard four patches; returns the outward axis."""
        dx, dy = b[0] - self.c[0], b[1] - self.c[1]
        ln = math.hypot(dx, dy)
        out = (dx / ln, dy / ln)
        self.add(FLOOR, ("disc", b[0], b[1], rb))
        self.add(PACKED, ("disc", b[0], b[1], rb - 2))
        self.plan["start"] = _snap(b)
        for kind, amount, u, v in (("food", 2000, 1.0, -6.5), ("food", 2000, 4.0, -5.0),
                                   ("minerals", 1500, 1.0, 6.5), ("minerals", 1500, 4.0, 5.0)):
            self.res(kind, amount, self.local(b, out, u, v))
        return out

    def side_cave(self, s, r: float, pool: bool = True) -> None:
        """Expansion: one food and one mineral patch, an optional pool at the back."""
        dx, dy = s[0] - self.c[0], s[1] - self.c[1]
        ln = math.hypot(dx, dy) or 1.0
        out = (dx / ln, dy / ln)
        self.add(FLOOR, ("disc", s[0], s[1], r))
        self.res("food", 1500, self.local(s, out, 0.0, -3.0))
        self.res("minerals", 1500, self.local(s, out, 0.0, 3.0))
        if pool:
            p = self.local(s, out, r - 1.0, 0.0)
            self.add(WATER, ("disc", p[0], p[1], 1.8))


def radial(sp: dict, rng) -> dict:
    """Cave, nest, anthill and tree: bases on a ring around a central cavern."""
    k, style = Kit(sp, rng), sp["theme"]
    n, a0, size = sp["players"], math.radians(sp["angle0"]), sp["width"]
    rb_dist, rc, rb = size * sp["base_r"], sp["centre_r"], sp.get("base_room", 10.0)
    amp = {"cave": 6.0, "nest": 2.0, "anthill": 2.5, "tree": 7.0}[style]
    b = k.pol(rb_dist, a0)
    out = k.base(b, rb)
    k.add(FLOOR, ("disc", k.c[0], k.c[1], rc))
    rs = rb_dist * 0.9
    s = k.pol(rs, a0 + k.step * 0.32)
    if style == "anthill":
        # Layered galleries: base -> outer ring, offset spoke -> inner ring -> core.
        g2, g1 = rc + 0.68 * (rb_dist - rc), rc + 0.34 * (rb_dist - rc)
        for g in (g1, g2):
            k.add(FLOOR, ("ring", k.c[0], k.c[1], g - 1.8, g + 1.8))
        k.tunnel(b, k.pol(g2, a0), LANE, amp, choke=True)
        k.tunnel(k.pol(g2, a0 + k.step / 2), k.pol(g1, a0 + k.step / 2), LANE, amp)
        k.tunnel(k.pol(g1, a0), k.pol(rc - 1, a0), LANE, amp, choke=True)
        s = k.pol(g2 + 1.0, a0 + k.step * 0.3)
        k.add(MUD, ("disc",) + k.pol(g1, a0 + k.step / 4) + (2.5,))
    else:
        k.tunnel(b, k.pol(rc - 1.0, a0), LANE if style != "nest" else WIDE, amp, choke=True)
        # Ring links to both neighbours (or both ways round, in a duel).
        rm = rb_dist * (0.98 if n > 2 else 0.8)
        for side in (1, -1):
            m = k.pol(rm, a0 + side * k.step / 2)
            k.tunnel(b, m, LANE, amp * (0.3 if style == "tree" else 1.0), choke=side < 0)
        k.add(MUD, ("disc",) + k.pol(rm, a0 + k.step / 2) + (2.6,))
    if style == "nest":
        g = (rc + rb_dist) / 2
        k.add(FLOOR, ("ring", k.c[0], k.c[1], g - 2.0, g + 2.0))
    k.tunnel(b, s, LANE, amp * 0.6)
    k.side_cave(s, 6.5, pool=style != "nest")
    if style == "nest":
        k.add(MUD, ("disc", s[0], s[1], 3.0))  # fungus garden bed
    if style == "tree":
        # Shaft rooms are rings round a column of living wood.
        k.add(WALL, ("disc", s[0], s[1], 1.8))
    # Dead end beyond the side cave.
    d = k.pol(rs * 1.12, a0 + k.step * 0.42)
    k.tunnel(s, d, CHOKE + 0.2, 2.0)
    k.add(FLOOR, ("disc", d[0], d[1], 3.0))
    # Secret short tunnel: side cave to the edge of the centre.
    k.plan["burrows"].append((k.local(s, out, -2.0, 0.0), _snap(k.pol(rc * 0.85, a0 + k.step * 0.3))))
    if style == "cave":
        k.add(CHASM, ("ring", k.c[0], k.c[1], rc * 0.38, rc * 0.68))
        k.add(BRIDGE, ("path", [k.pol(rc * 0.8, a0), k.pol(rc * 0.25, a0)], CHOKE))
    if style == "tree":
        k.add(WALL, ("disc", k.c[0], k.c[1], rc * 0.32))  # the heartwood column
        k.add(PACKED, ("ring", k.c[0], k.c[1], rc * 0.45, rc * 0.8))
        k.add(WATER, ("disc",) + k.pol(rc * 0.62, a0 + k.step / 2) + (2.0,))
        k.doodad("light_shaft", k.local(b, out, -4.0, 0.0), 1.2)
        k.doodad("light_shaft", k.pol(rc * 0.62, a0 + k.step / 4), 1.0)
    if style == "nest":
        k.add(PACKED, ("disc", k.c[0], k.c[1], rc * 0.55))  # queen chamber
        k.add(WATER, ("disc",) + k.pol(rc * 0.45, a0 + k.step / 2) + (1.6,))
        k.doodad("egg_cluster", k.pol(rc * 0.3, a0), 1.4)
    rich = k.pol(rc * 0.18, a0) if style == "cave" and n <= 4 else k.pol(rc * 0.75, a0 + k.step / 2)
    k.res("minerals", 2500, rich)
    return k.plan


def open_cavern(sp: dict, rng) -> dict:
    """Under a stone: one wide flat cavern held up by pillars; pill-bug tunnels round the rim."""
    k = Kit(sp, rng)
    a0, size, rc = math.radians(sp["angle0"]), sp["width"], sp["centre_r"]
    rb_dist = size * sp["base_r"]
    big = size * 0.44
    k.add(FLOOR, ("disc", k.c[0], k.c[1], big))
    b = k.pol(rb_dist, a0)
    out = k.base(b, 10.0)
    s = k.pol(rb_dist * 0.75, a0 + k.step * 0.3)
    k.side_cave(s, 6.0)
    keep = [(b, 14.0), (s, 9.0), (k.c, rc)]
    for _ in range(60):
        r, a = rng.uniform(rc, big - 4), a0 + rng.uniform(-k.step / 2, k.step / 2)
        p, pr = k.pol(r, a), rng.uniform(1.5, 3.2)
        if all(math.dist(p, q) > d + pr + 3 for q, d in keep):
            k.add(WALL, ("disc", p[0], p[1], pr))
            keep.append((p, pr + 3))
    for i in range(3):
        p = k.pol(rng.uniform(rc + 4, big - 6), a0 + rng.uniform(-1, 1) * k.step / 2)
        k.add(MUD, ("disc", p[0], p[1], rng.uniform(2.0, 3.5)))
    rim = [k.pol(big - 1, a0 + k.step * f) for f in (-0.18, 0.05, 0.3)]
    k.tunnel(rim[0], k.pol(big + 5, a0 - k.step * 0.05), CHOKE, 2.0)
    k.tunnel(rim[1], k.pol(big + 5, a0 + k.step * 0.18), CHOKE, 2.0)
    k.tunnel(k.pol(big + 5, a0 + k.step * 0.18), rim[2], CHOKE, 2.0)
    k.plan["burrows"].append((k.local(s, out, -2.0, 0.0), _snap(k.pol(rc * 0.8, a0 + k.step * 0.25))))
    k.res("minerals", 2500, k.pol(rc * 0.5, a0))
    return k.plan


def long_log(sp: dict, rng) -> dict:
    """Rotting log: one long corridor down the log, side chambers and beetle tunnels (mirror x and y)."""
    k = Kit(sp, rng)
    w, h = k.w, k.h
    mid = h / 2
    k.add(FLOOR, ("path", [(6.0, mid), (w - 6.0, mid)], WIDE))
    k.add(FLOOR, ("disc", w / 2, mid, 11.0))
    b = (w * 0.13, h * 0.24)
    out = k.base(b, 10.0)
    k.tunnel(b, (w * 0.22, mid), LANE, 3.0, choke=True)
    s = (w * 0.34, h * 0.2)
    k.side_cave(s, 6.5)
    k.tunnel(s, (w * 0.32, mid), LANE, 2.0)
    k.tunnel(b, (s[0] - 4, s[1] - 3), CHOKE + 0.1, 3.0)  # beetle tunnel, back door
    k.tunnel(b, (w * 0.04, h * 0.1), CHOKE + 0.2, 2.0)  # dead end
    k.add(FLOOR, ("disc", w * 0.045, h * 0.1, 3.0))
    k.add(CHASM, ("disc", w * 0.41, mid, 5.5))  # rot hole across the corridor
    k.add(BRIDGE, ("path", [(w * 0.41 - 7, mid), (w * 0.41 + 7, mid)], CHOKE))
    k.add(MUD, ("disc", w * 0.27, mid, 2.5))
    k.plan["burrows"].append((k.local(s, out, -2.0, 0.0), _snap((w / 2 - 5, mid - 6))))
    k.res("minerals", 2500, (w / 2 - 4, mid - 3))
    return k.plan


LAYOUTS = {"radial": radial, "open_cavern": open_cavern, "long_log": long_log}
