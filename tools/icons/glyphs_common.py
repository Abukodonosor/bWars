"""Glyph registry and small reusable props (droplets, flames, eggs, crowns,
webs, arrows...). Every glyph draws into a 128x128 box centred on (64, 64);
the frame's inner area is roughly 13..115."""

from __future__ import annotations

import math

from svg import Painter, f, mirror_x, polar, smooth, star, sym

GLYPHS: dict = {}


def glyph(fn):
    """Register a glyph function under its name."""
    if fn.__name__ in GLYPHS:
        raise ValueError(f"duplicate glyph {fn.__name__}")
    GLYPHS[fn.__name__] = fn
    return fn


def place(p: Painter, cx: float, cy: float, s: float):
    """Draw design-space (centred on 64,64) content at (cx, cy) scaled by s."""
    return p.group(f"translate({f(cx)} {f(cy)}) scale({f(s)}) translate(-64 -64)")


def mirrored(p: Painter, cx: float = 64.0):
    return p.group(mirror_x(cx))


# --- props ---

def droplet(p, cx, cy, s=1.0, fill="acid", shine=True):
    d = (f"M{f(cx)} {f(cy - 16 * s)} C{f(cx + 4 * s)} {f(cy - 8 * s)} {f(cx + 11 * s)} {f(cy - 1 * s)} "
         f"{f(cx + 11 * s)} {f(cy + 6 * s)} A{f(11 * s)} {f(11 * s)} 0 0 1 {f(cx - 11 * s)} {f(cy + 6 * s)} "
         f"C{f(cx - 11 * s)} {f(cy - 1 * s)} {f(cx - 4 * s)} {f(cy - 8 * s)} {f(cx)} {f(cy - 16 * s)} Z")
    p.path(d, fill, "ink", 2.5)
    if shine:
        p.shine(cx - 4.5 * s, cy + 3 * s, 2.6 * s, 5 * s, rot=20, opacity=0.7)


def flame(p, cx, cy, s=1.0, fill="fire", core=True):
    outer = [(cx, cy - 30 * s), (cx + 8 * s, cy - 14 * s), (cx + 16 * s, cy - 18 * s), (cx + 18 * s, cy + 2 * s),
             (cx + 12 * s, cy + 14 * s), (cx, cy + 18 * s), (cx - 12 * s, cy + 14 * s), (cx - 18 * s, cy + 2 * s),
             (cx - 14 * s, cy - 12 * s), (cx - 7 * s, cy - 6 * s)]
    p.blob(outer, fill, "ink", 2.5, tension=0.8)
    if core:
        inner = [(cx + 1 * s, cy - 12 * s), (cx + 8 * s, cy + 2 * s), (cx + 6 * s, cy + 11 * s),
                 (cx, cy + 13 * s), (cx - 6 * s, cy + 11 * s), (cx - 8 * s, cy + 3 * s)]
        p.blob(inner, "~fire_core", None, 0, tension=0.8)


def egg(p, cx, cy, rx=12, ry=15, fill="egg", rot=0.0, shine=True):
    pts = [(cx, cy - ry), (cx + rx * 0.8, cy - ry * 0.5), (cx + rx, cy + ry * 0.25),
           (cx + rx * 0.7, cy + ry * 0.8), (cx, cy + ry), (cx - rx * 0.7, cy + ry * 0.8),
           (cx - rx, cy + ry * 0.25), (cx - rx * 0.8, cy - ry * 0.5)]
    if rot:
        with p.group(f"rotate({f(rot)} {f(cx)} {f(cy)})"):
            p.blob(pts, fill, "ink", 2.5)
            if shine:
                p.shine(cx - rx * 0.35, cy - ry * 0.35, rx * 0.25, ry * 0.3, opacity=0.8)
    else:
        p.blob(pts, fill, "ink", 2.5)
        if shine:
            p.shine(cx - rx * 0.35, cy - ry * 0.35, rx * 0.25, ry * 0.3, opacity=0.8)


def crown(p, cx, cy, w=30, h=18, gems=True, points=3):
    """Gold crown sitting on (cx, cy) (bottom centre)."""
    half = w / 2
    top = []
    n = points * 2
    for i in range(n + 1):
        x = cx - half + w * i / n
        y = cy - h if i % 2 == 0 else cy - h * 0.45
        top.append((x, y))
    shape = [(cx - half, cy)] + top + [(cx + half, cy)]
    p.poly(shape, "gold", "ink", 2.2)
    p.rect(cx - half - 1, cy - 5, w + 2, 6, "gold", "ink", 2, rx=2)
    for i in range(0, n + 1, 2):
        x = cx - half + w * i / n
        p.circle(x, cy - h, 2.2, "~white" if not gems else "red", "ink", 1.2)
    if gems:
        p.circle(cx, cy - 2, 2.4, "blue", "ink", 1)


def web(p, cx, cy, r, spokes=8, rings=4, color="silk_line", width=1.6, rot=0.0, start=0, end=None):
    """Radial web: spokes and sagging rings (open strokes, no outline)."""
    end = spokes if end is None else end
    angs = [rot + 360.0 * i / spokes for i in range(spokes)]
    for i in range(start, end):
        x, y = polar(cx, cy, r, angs[i])
        p.line(cx, cy, x, y, color, width, outline=False)
    for k in range(1, rings + 1):
        rr = r * k / (rings + 0.3)
        d = []
        idx = list(range(start, end + 1)) if end < spokes else list(range(spokes + 1))
        for j, i in enumerate(idx):
            a = angs[i % spokes]
            x, y = polar(cx, cy, rr, a)
            if j == 0:
                d.append(f"M{f(x)} {f(y)}")
            else:
                pa = angs[(i - 1) % spokes] if i > 0 else angs[-1]
                mid = (a + pa) / 2 if abs(a - pa) < 180 else (a + pa + 360) / 2
                mx, my = polar(cx, cy, rr * 0.86, mid)
                d.append(f"Q{f(mx)} {f(my)} {f(x)} {f(y)}")
        p.stroke(" ".join(d), color, width * 0.85, outline=False)


def arrow(p, x1, y1, x2, y2, fill="gold", width=7.0, head=14.0):
    """Thick straight arrow from (x1,y1) to (x2,y2) as one outlined polygon."""
    ang = math.atan2(y2 - y1, x2 - x1)
    ux, uy = math.cos(ang), math.sin(ang)
    nx, ny = -uy, ux
    bx, by = x2 - ux * head, y2 - uy * head
    w = width / 2
    pts = [(x1 + nx * w, y1 + ny * w), (bx + nx * w, by + ny * w), (bx + nx * head * 0.75, by + ny * head * 0.75),
           (x2, y2), (bx - nx * head * 0.75, by - ny * head * 0.75), (bx - nx * w, by - ny * w),
           (x1 - nx * w, y1 - ny * w)]
    p.poly(pts, fill, "ink", 2.5)


def curved_arrow(p, cx, cy, r, a0, a1, fill="gold", width=8.0, head=13.0):
    """Arrow along a circular arc from angle a0 to a1 (degrees, clockwise if a1>a0)."""
    steps = 16
    outer, inner = [], []
    sign = 1 if a1 > a0 else -1
    head_deg = math.degrees(head / r) * sign
    for i in range(steps + 1):
        a = a0 + (a1 - head_deg - a0) * i / steps
        outer.append(polar(cx, cy, r + width / 2, a))
        inner.append(polar(cx, cy, r - width / 2, a))
    tip = polar(cx, cy, r, a1)
    ab = a1 - head_deg
    pts = outer + [polar(cx, cy, r + head * 0.7, ab), tip, polar(cx, cy, r - head * 0.7, ab)] + inner[::-1]
    p.poly(pts, fill, "ink", 2.5)


def shield(p, cx, cy, w=40, h=48, fill="steel", rim="gold", boss=True):
    half = [(cx, cy - h / 2), (cx + w / 2, cy - h / 2 + 4), (cx + w / 2, cy), (cx + w * 0.3, cy + h * 0.3),
            (cx, cy + h / 2)]
    pts = sym(half, cx)
    p.poly(pts, rim, "ink", 2.5)
    inner = [(x + (cx - x) * 0.18, y + (cy - y) * 0.16) for x, y in pts]
    p.poly(inner, fill, "ink", 1.5)
    if boss:
        p.circle(cx, cy - 2, w * 0.12, rim, "ink", 1.5)
    p.shine(cx - w * 0.18, cy - h * 0.22, w * 0.1, h * 0.14, rot=10, opacity=0.5)


def sword(p, x, y, length=70, ang=-45.0, s=1.0):
    """Sword with hilt at (x, y) pointing at ang degrees."""
    with p.group(f"translate({f(x)} {f(y)}) rotate({f(ang + 90)}) scale({f(s)})"):
        p.poly([(-5, -10), (-5, -length + 8), (0, -length), (5, -length + 8), (5, -10)], "steel", "ink", 2.2)
        p.line(0, -14, 0, -length + 10, "~steel_dark", 1.5, outline=False, opacity=0.6)
        p.rect(-14, -12, 28, 6, "gold", "ink", 2, rx=2)
        p.rect(-3.5, -6, 7, 16, "wood", "ink", 2, rx=2)
        p.circle(0, 13, 4.5, "gold", "ink", 2)


def hole(p, cx, cy, rx, ry, rim="earth"):
    p.ellipse(cx, cy, rx + 6, ry + 4, rim, "ink", 2.5)
    p.ellipse(cx, cy + 1, rx, ry, "hole", "ink", 2)
    p.ellipse(cx, cy - ry * 0.35, rx * 0.7, ry * 0.35, "~#3a2414", None, 0, opacity=0.5)


def mound(p, cx, base, w, h, fill="earth", bumps=5, seed=0):
    """Earthen dome with a lumpy outline, sitting on y=base."""
    pts = [(cx + w / 2, base)]
    for i in range(1, bumps * 2):
        t = i / (bumps * 2)
        a = math.pi * t
        r = 1.0 + (0.05 if (i + seed) % 2 else -0.03)
        pts.append((cx + math.cos(a) * w / 2 * r, base - math.sin(a) * h * r))
    pts.append((cx - w / 2, base))
    p.blob(pts, fill, "ink", 2.5, tension=0.9)
    # Soil strata.
    for k in (0.35, 0.65):
        yy = base - h * k
        hw = w / 2 * math.sqrt(max(0.0, 1 - k * k)) * 0.85
        p.stroke(f"M{f(cx - hw)} {f(yy)} Q{f(cx)} {f(yy + 5)} {f(cx + hw)} {f(yy)}", "~earth_dark", 1.6, outline=False,
                 opacity=0.6)


def arch(p, cx, base, w, h, fill="hole"):
    d = (f"M{f(cx - w / 2)} {f(base)} L{f(cx - w / 2)} {f(base - h + w / 2)} "
         f"A{f(w / 2)} {f(w / 2)} 0 0 1 {f(cx + w / 2)} {f(base - h + w / 2)} L{f(cx + w / 2)} {f(base)} Z")
    p.path(d, fill, "ink", 2)


def ground(p, y, fill="earth_dark", x0=10, x1=118):
    p.path(f"M{f(x0)} {f(y)} Q40 {f(y - 5)} 64 {f(y - 2)} T{f(x1)} {f(y)} L{f(x1)} 120 L{f(x0)} 120 Z", fill, "ink", 2)


def rays(p, cx, cy, r0, r1, n=12, color="~glow", width=3.0, rot=0.0, opacity=0.6):
    for i in range(n):
        a = rot + 360.0 * i / n
        x0, y0 = polar(cx, cy, r0, a)
        x1, y1 = polar(cx, cy, r1, a)
        p.line(x0, y0, x1, y1, color, width, outline=False, opacity=opacity)


def sparkle(p, cx, cy, r, color="~white", opacity=0.9):
    p.poly(star(cx, cy, r, r * 0.22, 4), color, None, 0, opacity=opacity)


def helix(p, cx, top, bottom, amp=12, turns=1.5, a="accent", b="steel", rungs=True):
    n = 40
    s1, s2 = [], []
    for i in range(n + 1):
        t = i / n
        y = top + (bottom - top) * t
        ph = t * turns * 2 * math.pi
        s1.append((cx + math.sin(ph) * amp, y, math.cos(ph)))
        s2.append((cx - math.sin(ph) * amp, y, -math.cos(ph)))
    if rungs:
        for i in range(2, n, 4):
            p.line(s1[i][0], s1[i][1], s2[i][0], s2[i][1], "~white", 2.2, outline=False, opacity=0.75)
    # Back strands first, front strands on top, so the twist reads.
    for front in (False, True):
        for strand, col in ((s1, a), (s2, b)):
            seg = []
            for x, y, z in strand:
                if (z >= 0) == front:
                    seg.append((x, y))
                elif seg:
                    if len(seg) > 1:
                        p.stroke("M" + " L".join(f"{f(x)} {f(y)}" for x, y in seg), col, 5.0)
                    seg = []
            if len(seg) > 1:
                p.stroke("M" + " L".join(f"{f(x)} {f(y)}" for x, y in seg), col, 5.0)


def speed_lines(p, x, y, n=3, length=26, gap=9, color="~white", opacity=0.7):
    for i in range(n):
        yy = y + (i - (n - 1) / 2) * gap
        xx = x - (i % 2) * 6
        p.line(xx - length, yy, xx, yy, color, 3, outline=False, opacity=opacity)


def waves(p, cx, cy, r0, n=3, step=9, a0=-50, a1=50, color="~white", width=3.5, opacity=0.8):
    for i in range(n):
        r = r0 + i * step
        x0, y0 = polar(cx, cy, r, a0)
        x1, y1 = polar(cx, cy, r, a1)
        p.stroke(f"M{f(x0)} {f(y0)} A{f(r)} {f(r)} 0 0 1 {f(x1)} {f(y1)}", color, width, outline=False,
                 opacity=opacity * (1 - i * 0.18))


def heart(p, cx, cy, s=1.0, fill="heart"):
    d = (f"M{f(cx)} {f(cy + 16 * s)} C{f(cx - 26 * s)} {f(cy - 2 * s)} {f(cx - 14 * s)} {f(cy - 22 * s)} "
         f"{f(cx)} {f(cy - 9 * s)} C{f(cx + 14 * s)} {f(cy - 22 * s)} {f(cx + 26 * s)} {f(cy - 2 * s)} {f(cx)} {f(cy + 16 * s)} Z")
    p.path(d, fill, "ink", 2.5)
    p.shine(cx - 8 * s, cy - 8 * s, 4 * s, 3 * s, rot=-30, opacity=0.6)


def plus(p, cx, cy, s=1.0, fill="gold"):
    a, b = 6 * s, 18 * s
    p.poly([(cx - a, cy - b), (cx + a, cy - b), (cx + a, cy - a), (cx + b, cy - a), (cx + b, cy + a), (cx + a, cy + a),
            (cx + a, cy + b), (cx - a, cy + b), (cx - a, cy + a), (cx - b, cy + a), (cx - b, cy - a), (cx - a, cy - a)],
           fill, "ink", 2.5)


def crystal(p, cx, cy, s=1.0, fill="crystal"):
    pts = [(cx, cy - 22 * s), (cx + 10 * s, cy - 8 * s), (cx + 8 * s, cy + 14 * s), (cx, cy + 20 * s),
           (cx - 8 * s, cy + 14 * s), (cx - 10 * s, cy - 8 * s)]
    p.poly(pts, fill, "ink", 2.5)
    p.poly([(cx, cy - 22 * s), (cx + 10 * s, cy - 8 * s), (cx, cy - 2 * s)], "~#ffffff", None, 0, opacity=0.55)
    p.poly([(cx, cy - 2 * s), (cx + 8 * s, cy + 14 * s), (cx, cy + 20 * s)], "~crystal_dark", None, 0, opacity=0.6)


def smooth_open(points) -> str:
    return smooth(points, closed=False)
