"""SVG building blocks for the icon generator: colour maths, smooth paths and a
painter that draws the same glyph three ways (full colour, drop shadow, flat
minimap silhouette). Stdlib only; every number is rounded so output is stable
across Python versions and machines."""

from __future__ import annotations

import math
import re

HEX_RE = re.compile(r"#([0-9a-fA-F]{6})\b")


# --- numbers and colours ---

def f(v: float) -> str:
    """Compact, stable number formatting (2 decimals, no trailing zeros)."""
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def rgb(hex_col: str) -> tuple[float, float, float]:
    h = hex_col.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))  # type: ignore[return-value]


def hexc(r: float, g: float, b: float) -> str:
    c = [max(0, min(255, round(x * 255))) for x in (r, g, b)]
    return "#%02x%02x%02x" % tuple(c)


def mix(a: str, b: str, t: float) -> str:
    ra, rb = rgb(a), rgb(b)
    return hexc(*(x + (y - x) * t for x, y in zip(ra, rb)))


def lighten(c: str, t: float) -> str:
    return mix(c, "#ffffff", t)


def darken(c: str, t: float) -> str:
    return mix(c, "#000000", t)


def luma(c: str) -> float:
    r, g, b = rgb(c)
    return 0.299 * r + 0.587 * g + 0.114 * b


def recolor(svg: str, fn) -> str:
    """Apply fn(hex) -> hex to every colour literal in an SVG string."""
    return HEX_RE.sub(lambda m: fn("#" + m.group(1).lower()), svg)


# --- geometry ---

def pts(points) -> str:
    return " ".join(f"{f(x)},{f(y)}" for x, y in points)


def sym(half, cx: float = 64.0):
    """Right half of a symmetric outline (top to bottom) -> full closed loop."""
    left = [(2 * cx - x, y) for x, y in reversed(half) if abs(x - cx) > 1e-6]
    return list(half) + left


def smooth(points, closed: bool = True, tension: float = 1.0) -> str:
    """Catmull-Rom spline through points as cubic Bezier path data."""
    n = len(points)
    if n < 3:
        return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in points)
    d = [f"M{f(points[0][0])} {f(points[0][1])}"]
    rng = range(n) if closed else range(n - 1)
    for i in rng:
        p0 = points[(i - 1) % n] if closed or i > 0 else points[0]
        p1 = points[i]
        p2 = points[(i + 1) % n]
        p3 = points[(i + 2) % n] if closed or i + 2 < n else points[n - 1]
        k = tension / 6.0
        c1 = (p1[0] + (p2[0] - p0[0]) * k, p1[1] + (p2[1] - p0[1]) * k)
        c2 = (p2[0] - (p3[0] - p1[0]) * k, p2[1] - (p3[1] - p1[1]) * k)
        d.append(f"C{f(c1[0])} {f(c1[1])} {f(c2[0])} {f(c2[1])} {f(p2[0])} {f(p2[1])}")
    if closed:
        d.append("Z")
    return " ".join(d)


def polar(cx: float, cy: float, r: float, deg: float) -> tuple[float, float]:
    a = math.radians(deg)
    return (cx + math.cos(a) * r, cy + math.sin(a) * r)


def star(cx, cy, r_out, r_in, n, rot=-90.0):
    out = []
    for i in range(n * 2):
        r = r_out if i % 2 == 0 else r_in
        out.append(polar(cx, cy, r, rot + i * 180.0 / n))
    return out


def ngon(cx, cy, r, n, rot=-90.0):
    return [polar(cx, cy, r, rot + i * 360.0 / n) for i in range(n)]


# --- document ---

class Doc:
    """Collects <defs> (gradients, clips) with deterministic ids."""

    def __init__(self) -> None:
        self.defs: list[str] = []
        self._cache: dict[tuple, str] = {}

    def _add(self, key: tuple, body_fn) -> str:
        if key in self._cache:
            return self._cache[key]
        gid = f"g{len(self._cache)}"
        self._cache[key] = gid
        self.defs.append(body_fn(gid))
        return gid

    def linear(self, stops, x1=0.0, y1=0.0, x2=0.0, y2=1.0) -> str:
        key = ("lin", tuple(stops), x1, y1, x2, y2)

        def body(gid):
            s = "".join(_stop(st) for st in stops)
            return (f'<linearGradient id="{gid}" x1="{f(x1)}" y1="{f(y1)}" x2="{f(x2)}" y2="{f(y2)}">'
                    f"{s}</linearGradient>")
        return "url(#%s)" % self._add(key, body)

    def radial(self, stops, cx=0.5, cy=0.5, r=0.5, fx=None, fy=None) -> str:
        fx = cx if fx is None else fx
        fy = cy if fy is None else fy
        key = ("rad", tuple(stops), cx, cy, r, fx, fy)

        def body(gid):
            s = "".join(_stop(st) for st in stops)
            return (f'<radialGradient id="{gid}" cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" fx="{f(fx)}" fy="{f(fy)}">'
                    f"{s}</radialGradient>")
        return "url(#%s)" % self._add(key, body)

    def clip_rect(self, x, y, w, h, rx) -> str:
        key = ("clip", x, y, w, h, rx)

        def body(gid):
            return (f'<clipPath id="{gid}"><rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" '
                    f'rx="{f(rx)}"/></clipPath>')
        return "url(#%s)" % self._add(key, body)

    def render(self, body: list[str], size: int, view: int = 128) -> str:
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" '
                f'viewBox="0 0 {view} {view}"><defs>{"".join(self.defs)}</defs>{"".join(body)}</svg>\n')


def _stop(st) -> str:
    off, col = st[0], st[1]
    op = st[2] if len(st) > 2 else 1.0
    o = "" if op >= 1.0 else f' stop-opacity="{f(op)}"'
    return f'<stop offset="{f(off)}" stop-color="{col}"{o}/>'


# --- painter ---

class Painter:
    """Draws glyph shapes into a list of SVG elements.

    Fills and strokes are palette keys, not colours, so one glyph function
    renders as a full-colour icon, as a black drop shadow, or as a flat
    faction-coloured minimap silhouette. Keys:
      a palette name ("body", "dark", "eye", ...) -> palette value; a value
        that is a tuple is a vertical gradient (top, bottom);
      "ink"  the outline colour;
      a key starting with "~" is decoration (shine, glow): skipped in
        shadow and flat modes so silhouettes stay clean;
      a literal "#rrggbb" is used as is (full mode only).
    """

    def __init__(self, doc: Doc, palette: dict, mode: str = "full", flat_color: str = "#ffffff") -> None:
        self.doc = doc
        self.pal = palette
        self.mode = mode
        self.flat = flat_color
        self.out: list[str] = []
        self.sw_scale = 2.2 if mode == "flat" else 1.0

    # colour resolution
    def paint(self, key) -> str | None:
        if key is None or key == "none":
            return "none"
        deco = isinstance(key, str) and key.startswith("~")
        if self.mode != "full":
            if deco:
                return None
            if self.mode == "shadow":
                return "#000000"
            return "#000000" if key == "ink" else self.flat
        if deco:
            key = key[1:]
        if key == "ink":
            return self.pal.get("ink", "#0b0705")
        val = self.pal.get(key, key)
        if isinstance(val, tuple):
            if len(val) == 2:
                return self.doc.linear([(0, val[0]), (1, val[1])])
            if len(val) == 3 and val[0] == "radial":
                return self.doc.radial([(0, val[1]), (1, val[2])], cx=0.4, cy=0.35, r=0.7)
        if isinstance(val, str) and val.startswith("#"):
            return val
        raise KeyError(f"unknown paint {key!r}")

    def _attrs(self, fill, stroke, sw, opacity, extra="") -> str | None:
        fp = self.paint(fill)
        sp = self.paint(stroke) if stroke else "none"
        if fp is None or sp is None:
            return None
        a = f'fill="{fp}"'
        if sp != "none" and sw > 0:
            a += (f' stroke="{sp}" stroke-width="{f(sw * self.sw_scale)}" stroke-linejoin="round"'
                  f' stroke-linecap="round"')
        if opacity < 1.0 and self.mode == "full":
            a += f' opacity="{f(opacity)}"'
        if self.mode == "shadow" and opacity < 1.0:
            return None if opacity < 0.5 else a
        return a + extra

    def path(self, d, fill="body", stroke="ink", sw=2.5, opacity=1.0):
        a = self._attrs(fill, stroke, sw, opacity)
        if a:
            self.out.append(f'<path d="{d}" {a}/>')

    def blob(self, points, fill="body", stroke="ink", sw=2.5, opacity=1.0, tension=1.0):
        self.path(smooth(points, True, tension), fill, stroke, sw, opacity)

    def poly(self, points, fill="body", stroke="ink", sw=2.5, opacity=1.0):
        a = self._attrs(fill, stroke, sw, opacity)
        if a:
            self.out.append(f'<polygon points="{pts(points)}" {a}/>')

    def circle(self, cx, cy, r, fill="body", stroke="ink", sw=2.5, opacity=1.0):
        a = self._attrs(fill, stroke, sw, opacity)
        if a:
            self.out.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" {a}/>')

    def ellipse(self, cx, cy, rx, ry, fill="body", stroke="ink", sw=2.5, opacity=1.0, rot=0.0):
        a = self._attrs(fill, stroke, sw, opacity)
        if a:
            t = f' transform="rotate({f(rot)} {f(cx)} {f(cy)})"' if rot else ""
            self.out.append(f'<ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(rx)}" ry="{f(ry)}" {a}{t}/>')

    def rect(self, x, y, w, h, fill="body", stroke="ink", sw=2.5, rx=0.0, opacity=1.0):
        a = self._attrs(fill, stroke, sw, opacity)
        if a:
            self.out.append(f'<rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" rx="{f(rx)}" {a}/>')

    def stroke(self, d, color="body", width=4.0, outline=True, opacity=1.0):
        """An open stroke with an ink outline under it (legs, antennae, threads)."""
        if outline:
            sp = self.paint("ink")
            if sp is not None:
                self.out.append(f'<path d="{d}" fill="none" stroke="{sp}" stroke-width="{f((width + 3) * self.sw_scale)}"'
                                f' stroke-linecap="round" stroke-linejoin="round"/>')
        sp = self.paint(color)
        if sp is None:
            return
        if self.mode == "shadow" and outline:
            return  # the outline pass already gives the shadow
        op = f' opacity="{f(opacity)}"' if opacity < 1.0 and self.mode == "full" else ""
        self.out.append(f'<path d="{d}" fill="none" stroke="{sp}" stroke-width="{f(width * self.sw_scale)}"'
                        f' stroke-linecap="round" stroke-linejoin="round"{op}/>')

    def line(self, x1, y1, x2, y2, color="body", width=4.0, outline=True, opacity=1.0):
        self.stroke(f"M{f(x1)} {f(y1)} L{f(x2)} {f(y2)}", color, width, outline, opacity)

    def group(self, transform: str):
        return _Group(self, transform)

    def shine(self, cx, cy, rx, ry, rot=0.0, opacity=0.55):
        """Specular glint: a soft white ellipse (decoration)."""
        self.ellipse(cx, cy, rx, ry, fill="~#ffffff", stroke=None, sw=0, opacity=opacity, rot=rot)


class _Group:
    def __init__(self, p: Painter, transform: str) -> None:
        self.p, self.t = p, transform

    def __enter__(self):
        self.p.out.append(f'<g transform="{self.t}">')
        return self.p

    def __exit__(self, *exc):
        self.p.out.append("</g>")
        return False


def mirror_x(cx: float = 64.0) -> str:
    return f"matrix(-1 0 0 1 {f(2 * cx)} 0)"
