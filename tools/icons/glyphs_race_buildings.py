"""Race building glyphs (docs/building_identity.md): one backdrop per race in its material
language (ant soil mound, spider web and bone posts, termite clay chimneys, centipede pit and
ribbed hatch, wasp paper comb), plus a prop that says what the building makes or does
(chimney and embers, eggs, rack, launcher arm, tower, cup, cross, tunnel, crown, wall).
Catalog rows: catalog_race_buildings.py."""

from __future__ import annotations

from glyphs_common import arch, egg, flame, glyph, ground, mound, plus, sparkle, web


CLAY, RUST, PAPER, BAND, BIO, VIOLET = "~#e2c9a0", "~#8a3a1a", "~#bdb8ae", "~#f2c21a", "~#5cffb0", "~#b07aff"


def _prop(p, prop: str, n: int, glow: str, mat: str) -> None:
    """Role prop over the backdrop, centred around (64, 48)."""
    if prop == "chimney":
        p.rect(70, 22, 14, 34, mat, "ink", 2.4)
        flame(p, 77, 18, 0.45)
    elif prop == "eggs":
        for i in range(max(3, n)):
            egg(p, 44 + i * 13, 54 - (i % 2) * 8, 7, 9)
    elif prop == "rack":
        p.rect(36, 30, 56, 6, "wood", "ink", 2)
        for i in range(5):
            p.poly([(42 + i * 11, 34), (46 + i * 11, 34), (44 + i * 11, 64)], "steel", "ink", 1.6)
    elif prop == "arm":
        p.line(44, 70, 84, 26, "wood", 6)
        p.circle(86, 24, 8, "stone", "ink", 2)
    elif prop == "tower":
        h = 14 + n * 10
        p.poly([(56, 70), (60, 70 - h), (68, 70 - h), (72, 70)], mat, "ink", 2.4)
        p.circle(64, 66 - h, 7, glow, "ink", 2)
    elif prop == "orb":
        p.circle(64, 40, 12, glow, "ink", 2.4)
        sparkle(p, 64, 40, 12)
    elif prop == "cup":
        p.path("M42 40 L86 40 L78 62 L50 62 Z", mat, "ink", 2.4)
        p.ellipse(64, 40, 22, 5, glow, "ink", 1.6)
    elif prop == "cross":
        plus(p, 64, 44, 1.0, "heal")
    elif prop == "tunnel":
        arch(p, 64, 66, 26, 24, "hole")
    elif prop == "crown":
        p.poly([(44, 52), (48, 30), (56, 42), (64, 26), (72, 42), (80, 30), (84, 52)], "gold", "ink", 2.4)
    elif prop == "wall":
        for i in range(3):
            p.rect(36 + i * 20, 40 - (i % 2) * 6, 16, 30, mat, "ink", 2.2)
    elif prop == "cocoon":
        for i in range(max(2, n)):
            p.ellipse(46 + i * 18, 46, 6, 13, "silk", "ink", 2)
    elif prop == "web":
        web(p, 64, 44, 22, spokes=8, rings=3, color="~silk_line", width=1.4)
    elif prop == "levels":
        for i in range(n):
            p.rect(40 + i * 16, 50 - i * 10, 12, 20 + i * 10, mat, "ink", 2)
    elif prop == "barrel":
        p.line(48, 66, 86, 30, mat, 10)
        p.circle(88, 28, 6, glow, "ink", 2)
    elif prop == "fungus":
        for x in (46, 64, 82):
            p.ellipse(x, 50, 10, 6, "mushroom", "ink", 2)
    elif prop == "worms":
        for x in (46, 58, 70, 82):
            p.line(x, 26, x, 44, "~#2a2a22", 1.2, outline=False)
            p.circle(x, 46, 3, glow, None, 0)


@glyph
def ant_bld(p, prop="", n=1):
    """Ants: a packed-soil mound with amber chambers."""
    ground(p, 106)
    mound(p, 64, 108, 98, 36, seed=11)
    arch(p, 64, 108, 18, 18, "hole")
    p.circle(40, 96, 4, "~#ffb347", None, 0)
    p.circle(88, 96, 4, "~#ffb347", None, 0)
    _prop(p, prop, n, "~#ffb347", "earth")


@glyph
def spider_bld(p, prop="", n=1):
    """Spiders: a web strung between bone posts on a basalt slab."""
    p.rect(20, 98, 88, 12, "~#3a3640", "ink", 2.4, rx=4)
    for x in (26, 102):
        p.poly([(x - 4, 100), (x, 30), (x + 4, 100)], "egg", "ink", 2)
    web(p, 64, 66, 40, spokes=9, rings=3, color="~silk_line", width=1.2)
    p.stroke("M26 32 Q64 44 102 32", "~silk_line", 1.6, outline=False)
    _prop(p, prop, n, VIOLET, "~#3a3640")


@glyph
def termite_bld(p, prop="", n=1):
    """Termites: a pale clay mound with chimneys and a rust band."""
    ground(p, 106)
    p.path("M22 108 Q30 70 46 56 L82 56 Q98 70 106 108 Z", CLAY, "ink", 3)
    p.stroke("M30 90 Q64 98 98 90", RUST, 4, outline=False)
    for x, h in ((34, 22), (94, 18)):
        p.rect(x - 4, 76 - h, 8, h + 8, CLAY, "ink", 2)
        p.ellipse(x, 76 - h, 4, 2, "hole", None, 0)
    arch(p, 64, 108, 16, 16, "hole")
    _prop(p, prop, n, "~#ffb060", CLAY)


@glyph
def centipede_bld(p, prop="", n=1):
    """Centipedes: a dark pit under folded ribbed hatch plates, green glow."""
    ground(p, 104)
    p.ellipse(64, 96, 48, 14, "earth_dark", "ink", 3)
    p.ellipse(64, 96, 36, 9, "hole", None, 0)
    p.ellipse(64, 96, 30, 6, BIO, None, 0, opacity=0.35)
    for i, x in enumerate((24, 40, 88, 104)):
        p.ellipse(x, 84 + (i % 2) * 4, 7, 14, "~#3a2a1e", "ink", 2, rot=-20 if x < 64 else 20)
    p.stroke("M20 104 Q64 112 108 104", RUST, 3, outline=False)
    _prop(p, prop, n, BIO, "~#3a2a1e")


@glyph
def wasp_bld(p, prop="", n=1):
    """Wasps: grey paper hex cells with yellow and black bands."""
    for i, (x, y) in enumerate(((44, 98), (64, 92), (84, 98), (54, 80), (74, 80))):
        pts = [(x + 10 * c, y + 10 * s) for c, s in ((1, 0), (0.5, 0.87), (-0.5, 0.87), (-1, 0), (-0.5, -0.87), (0.5, -0.87))]
        p.poly(pts, PAPER, "ink", 2)
        p.circle(x, y, 3, "~#ffb020" if i % 2 else "hole", None, 0)
    p.stroke("M26 110 L102 110", BAND, 5, outline=False)
    p.stroke("M30 116 L98 116", "~#14120e", 4, outline=False)
    _prop(p, prop, n, "~#ffb020", PAPER)



