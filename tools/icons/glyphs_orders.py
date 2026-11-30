"""Order glyphs added after the first command card: surround, cancel cocoon,
follow and force attack."""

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


def _chain_link(p, cx, cy, rot, fill="gold"):
    """One oval chain link (outline only), rotated by `rot` degrees."""
    p.ellipse(cx, cy, 15, 9, None, "ink", 9, rot=rot)
    p.ellipse(cx, cy, 15, 9, None, fill, 5, rot=rot)


@glyph
def order_follow(p):
    """Follow: a chain of two links pulling toward an arrow head."""
    _chain_link(p, 42, 78, -35)
    _chain_link(p, 62, 62, -35, "steel")
    arrow(p, 72, 54, 104, 26, "green", 8, 16)


@glyph
def order_force_attack(p):
    """Force attack: crosshair with a broken chain link (attack your own)."""
    p.circle(64, 64, 34, None, "ink", 9)
    p.circle(64, 64, 34, None, "red", 5)
    for x1, y1, x2, y2 in ((64, 18, 64, 40), (64, 88, 64, 110), (18, 64, 40, 64), (88, 64, 110, 64)):
        p.stroke(f"M{x1} {y1} L{x2} {y2}", "red", 6)
    p.stroke("M50 72 Q50 56 60 56", "gold", 6)
    p.stroke("M78 56 Q78 72 68 72", "gold", 6)


@glyph
def order_demolish(p):
    """Demolish: a mound split by a crack, with falling chunks."""
    p.poly([(26, 100), (40, 52), (64, 36), (88, 52), (102, 100)], "earth", "ink", 3)
    p.stroke("M64 38 L58 58 L70 70 L60 86 L66 100", "ink", 5, outline=False)
    for x, y in ((30, 34), (96, 30), (104, 46)):
        p.poly([(x, y), (x + 8, y + 2), (x + 6, y + 9), (x - 1, y + 7)], "earth", "ink", 2)
