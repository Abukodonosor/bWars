"""Order glyphs added after the first command card: surround and cancel cocoon."""

from __future__ import annotations

from glyphs_common import arrow, glyph
from svg import polar


@glyph
def order_surround(p):
    """Surround: four arrows closing in on a ringed target."""
    p.circle(64, 64, 14, "red", "ink", 3)
    p.circle(64, 64, 5, "ink", None, 0)
    for a in (45, 135, 225, 315):
        x1, y1 = polar(64, 64, 54, a)
        x2, y2 = polar(64, 64, 24, a)
        arrow(p, x1, y1, x2, y2, "gold", 7, 14)


@glyph
def order_cancel_cocoon(p):
    """Cancel cocoon: a silk cocoon struck through, the unit comes back out."""
    p.ellipse(56, 66, 20, 36, "silk", "ink", 3)
    for k in range(-2, 3):
        y = 66 + k * 11
        p.stroke(f"M37 {y + 4} Q56 {y - 6} 75 {y + 2}", "~#7aa8a4", 1.6, outline=False)
    p.poly([(78, 78), (84, 72), (94, 82), (104, 72), (110, 78), (100, 88), (110, 98), (104, 104), (94, 94),
            (84, 104), (78, 98), (88, 88)], "red", "ink", 2.5)
