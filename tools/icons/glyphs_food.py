"""Food drop-off glyphs, one per race: the same low, wide basin silhouette as the models
(client/scripts/models/buildings/food_kit.gd) filled with that race's food, so the build
menu reads "food store" at a glance and the race from the contents. Rows: catalog_food.py."""

from __future__ import annotations

from glyphs_common import droplet, glyph, ground, web

RIM = {"ants": "earth", "spiders": "~#3a3640", "termites": "~#e2c9a0", "centipedes": "earth_dark",
       "wasps": "~#bdb8ae", "parasites": "~#c08a86"}
FILL = {"ants": "leaf", "spiders": "silk", "termites": "~#6a4a30", "centipedes": "~#2c2418",
        "wasps": "~#bdb8ae", "parasites": "~#8a0a0c"}


def _basin(p, race: str) -> None:
    ground(p, 104)
    p.path("M14 98 Q18 80 32 76 L96 76 Q110 80 114 98 Q64 112 14 98 Z", RIM[race], "ink", 3)
    p.ellipse(64, 82, 44, 9, FILL[race], "ink", 2)


def _hex(p, x, y, r, fill):
    pts = [(x + r * c, y + r * s * 0.55) for c, s in ((1, 0), (0.5, 0.87), (-0.5, 0.87), (-1, 0), (-0.5, -0.87), (0.5, -0.87))]
    p.poly(pts, fill, "ink", 1.6)


@glyph
def food_bld(p, race="ants"):
    _basin(p, race)
    if race == "ants":
        # A sap stem and grazing aphids, honeydew on the leaf.
        p.stroke("M64 80 Q62 56 70 38", "~#4f7a22", 4)
        p.ellipse(78, 40, 12, 6, "leaf", "ink", 2, rot=-25)
        droplet(p, 84, 52, 0.45, fill="gold")
        for x, y in ((40, 78), (54, 84), (82, 82), (94, 76)):
            p.ellipse(x, y - 4, 8, 6, "~#7ac043", "ink", 2)
    elif race == "spiders":
        for x in (26, 102):
            p.poly([(x - 3, 90), (x, 42), (x + 3, 90)], "egg", "ink", 2)
        p.stroke("M26 44 Q64 58 102 44", "~silk_line", 1.8, outline=False)
        for x, y in ((46, 66), (64, 70), (82, 66)):
            p.line(x, 52, x, y - 10, "~silk_line", 1.2, outline=False)
            p.ellipse(x, y, 6, 11, "silk", "ink", 2)
        web(p, 64, 82, 30, spokes=7, rings=1, color="~silk_line", width=1.0)
    elif race == "termites":
        for i, (x, y) in enumerate(((44, 82), (64, 78), (84, 82), (54, 88), (74, 88))):
            _hex(p, x, y, 10, "~#8a6a48")
            if i % 2 == 0:
                p.ellipse(x, y - 6, 8, 5, "~#c6f08a", "ink", 1.8)
        p.blob([(98, 76), (108, 70), (112, 78), (104, 82)], "~#9a7a50", "ink", 1.8)
    elif race == "centipedes":
        for x in (34, 50, 78, 94):
            p.stroke(f"M{x} 86 Q{x - 6} 56 {x + 6} 46", "~#e6dcc4", 4)
        p.ellipse(64, 80, 18, 8, "~#5a4a2a", "ink", 2)
        p.circle(46, 84, 6, "~#e6dcc4", "ink", 1.8)
        p.ellipse(64, 76, 30, 5, "~#7dff4a", None, 0, opacity=0.35)
        for x, y in ((70, 36), (60, 30), (80, 42)):
            p.circle(x, y, 2, "black", None, 0)
    elif race == "wasps":
        for i, (x, y) in enumerate(((40, 82), (56, 78), (72, 78), (88, 82), (48, 88), (64, 88), (80, 88))):
            _hex(p, x, y, 8, "~#d8d2c4")
            p.ellipse(x, y, 5, 3, "~#f6e2a0" if i % 3 else "~#ffb020", None, 0)
        p.ellipse(64, 70, 6, 4, "egg", "ink", 1.6)
        droplet(p, 90, 94, 0.4, fill="gold")
    else:
        # Parasites: a blood pool in a veined rim, bubbles.
        p.ellipse(64, 82, 40, 7, "~#d01a14", None, 0, opacity=0.6)
        for x in (24, 44, 84, 104):
            p.stroke(f"M{x} 96 Q{x + 4} 86 {x} 80", "~#5a0a14", 3, outline=False)
        for x, y, r in ((52, 78, 4), (70, 80, 3), (80, 76, 2.5)):
            p.circle(x, y, r, "~#ff5040", "ink", 1.4)
        droplet(p, 64, 50, 0.7, fill="red")
