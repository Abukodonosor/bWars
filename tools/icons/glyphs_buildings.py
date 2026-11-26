"""Building glyphs. Ant buildings are earthen mounds and chambers, spider
buildings are silk, burrows and stone. Each building has its own emblem so the
build menu reads at a glance."""

from __future__ import annotations

from glyphs_common import (arch, crown, droplet, egg, flame, ground, glyph, helix, hole, mirrored, mound,
                           rays, sparkle, web)
from svg import f, polar, sym


# --- ants ---

@glyph
def hive(p):
    """Town hall: a three-tier mound with glowing amber chambers."""
    ground(p, 104)
    mound(p, 64, 106, 100, 40, seed=1)
    mound(p, 64, 80, 72, 28, seed=2)
    mound(p, 64, 58, 44, 26, seed=3)
    for x, y, w in ((40, 106, 14), (64, 106, 16), (88, 106, 14), (50, 80, 10), (78, 80, 10), (64, 58, 10)):
        arch(p, x, y, w, w * 1.1, "hole")
        p.ellipse(x, y - w * 0.4, w * 0.28, w * 0.3, "~accent_flat", None, 0, opacity=0.8)
    p.poly([(60, 34), (64, 16), (68, 34)], "earth_dark", "ink", 2)
    p.poly([(64, 16), (80, 22), (64, 26)], "accent", "ink", 1.6)


@glyph
def fungus_garden(p):
    """Supply: a low mound sprouting mushroom caps."""
    ground(p, 104)
    mound(p, 64, 108, 96, 30, seed=4)
    for x, y, s in ((36, 88, 1.0), (92, 86, 1.05), (62, 74, 1.45)):
        p.path(f"M{f(x - 4 * s)} {f(y)} L{f(x - 5 * s)} {f(y + 20 * s)} L{f(x + 5 * s)} {f(y + 20 * s)} L{f(x + 4 * s)} {f(y)} Z",
               "fungus", "ink", 2)
        p.path(f"M{f(x - 20 * s)} {f(y + 3)} C{f(x - 20 * s)} {f(y - 22 * s)} {f(x + 20 * s)} {f(y - 22 * s)} "
               f"{f(x + 20 * s)} {f(y + 3)} Q{f(x)} {f(y - 3 * s)} {f(x - 20 * s)} {f(y + 3)} Z", "mushroom", "ink", 2.4)
        for dx, dy, r in ((-9, -6, 2.6), (3, -11, 3.0), (11, -4, 2.2), (-2, -2, 1.8)):
            p.circle(x + dx * s, y + dy * s, r * s, "~fungus", None, 0)
        p.shine(x - 8 * s, y - 10 * s, 4 * s, 2 * s, rot=-25, opacity=0.5)


@glyph
def feeder(p, style="ant"):
    """Drop-off post: a basket heaped with food."""
    if style == "ant":
        ground(p, 104)
        mound(p, 64, 104, 80, 26, seed=5)
    else:
        web(p, 64, 50, 52, spokes=9, rings=3, color="~silk_line", width=1.4)
    # Basket.
    p.path("M34 76 L94 76 L86 108 L42 108 Z", "wood", "ink", 2.8)
    for y in (84, 92, 100):
        p.line(38, y, 90, y, "~earth_dark", 1.6, outline=False, opacity=0.8)
    for x in (48, 64, 80):
        p.line(x, 78, x - 2 + (x - 64) * 0.1, 106, "~earth_dark", 1.6, outline=False, opacity=0.8)
    for x, y, r, k in ((50, 70, 9, "berry"), (66, 66, 10, "leaf" if style == "ant" else "fungus"), (80, 72, 8, "berry"),
                       (58, 60, 7, "berry")):
        p.circle(x, y, r, k, "ink", 2.2)
        p.shine(x - r * 0.35, y - r * 0.35, r * 0.25, r * 0.2, opacity=0.7)
    if style == "spider":
        # A wrapped fly on top instead of a leaf.
        p.ellipse(76, 50, 8, 12, "silk", "ink", 2, rot=20)
        p.stroke("M70 44 L82 48 M69 52 L82 56", "~#8ab8b4", 1.4, outline=False)


@glyph
def chitin_forge(p):
    """Anvil with a glowing chitin plate and sparks."""
    p.path("M28 70 L100 70 L94 80 L80 82 L78 98 L92 108 L36 108 L50 98 L48 82 L34 80 Z", "steel", "ink", 3)
    p.path("M30 70 Q18 66 16 58 L30 62 Z", "steel", "ink", 2.2)
    p.blob(sym([(64, 44), (80, 46), (86, 56), (78, 66), (64, 68)]), "accent", "ink", 2.5)
    p.stroke("M64 48 L64 66 M52 52 L76 52", "~fire_core", 1.6, outline=False, opacity=0.7)
    for i, (x, y) in enumerate(((94, 40), (104, 52), (30, 40), (86, 26), (44, 26))):
        sparkle(p, x, y, 6 - i * 0.6, "~fire_core")


@glyph
def nest_mound(p, emblem="acid"):
    """Mutation nest: a mound whose entrance glows with its caste's power."""
    ground(p, 104)
    mound(p, 64, 108, 92, 52, seed=6)
    arch(p, 64, 108, 30, 34, "hole")
    if emblem == "acid":
        p.ellipse(64, 96, 12, 8, "~acid_glow", None, 0, opacity=0.8)
        droplet(p, 64, 46, 1.0, "acid")
        for x, y in ((40, 72), (88, 76)):
            droplet(p, x, y, 0.4, "acid", shine=False)
    elif emblem == "fire":
        p.ellipse(64, 96, 12, 8, "~fire", None, 0, opacity=0.9)
        flame(p, 64, 52, 0.9)
        flame(p, 36, 78, 0.35)
        flame(p, 92, 80, 0.4)
    elif emblem == "soldier":
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.path("M70 34 Q96 40 84 74 Q80 56 66 50 Z", "dark_plate", "ink", 2.5)
            if ctx:
                ctx.__exit__(None, None, None)
        p.circle(64, 42, 7, "accent", "ink", 2)


@glyph
def caste_chamber(p):
    """Dome chamber crowned with a crossed-mandible crest (Soldier -> Major)."""
    ground(p, 104)
    p.path("M22 106 L22 70 Q64 26 106 70 L106 106 Z", "stone", "ink", 3)
    for x in (34, 50, 78, 94):
        p.line(x, 72 if x in (34, 94) else 58, x, 104, "~#000000", 1.6, outline=False, opacity=0.3)
    arch(p, 64, 106, 22, 30, "hole")
    p.ellipse(64, 94, 7, 6, "~accent_flat", None, 0, opacity=0.8)
    # Crest: two huge mandibles crossed over a shield.
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        p.path("M44 62 Q38 30 70 18 Q56 32 58 60 Z", "dark_plate", "ink", 2.5)
        if ctx:
            ctx.__exit__(None, None, None)
    p.blob(sym([(64, 30), (76, 34), (76, 48), (64, 58)]), "accent", "ink", 2.2)


@glyph
def beetle_pen(p):
    """A palisade pen with a rhino beetle horn rising behind it."""
    p.path("M52 86 C50 60 54 34 62 16 C66 10 76 10 78 18 C72 20 70 24 70 32 C70 52 72 70 72 86 Z", "beetle_horn", "ink", 3)
    p.blob(sym([(64, 64), (88, 68), (98, 84), (64, 92)]), "beetle_horn", "ink", 2.5)
    ground(p, 106)
    for i, x in enumerate(range(18, 116, 12)):
        top = 72 + (i % 2) * 5
        p.poly([(x - 5, 110), (x - 5, top + 6), (x, top), (x + 5, top + 6), (x + 5, 110)], "wood", "ink", 2)
    p.rect(14, 86, 100, 6, "wood", "ink", 2, rx=2)
    p.rect(14, 100, 100, 5, "wood", "ink", 2, rx=2)


@glyph
def royal_altar(p, style="ant"):
    """Hero altar: stepped stone with a floating crown and light."""
    rays(p, 64, 44, 16, 52, 12, "~glow", 3.5, opacity=0.5)
    p.rect(20, 96, 88, 14, "stone", "ink", 2.5, rx=2)
    p.rect(30, 84, 68, 14, "stone", "ink", 2.5, rx=2)
    p.rect(40, 70, 48, 16, "stone", "ink", 2.5, rx=2)
    p.rect(44, 74, 40, 4, "~accent_flat", None, 0, opacity=0.8)
    if style == "ant":
        crown(p, 64, 58, 40, 24, gems=True, points=3)
    else:
        # Spider shrine: violet orb in a cradle of legs.
        p.circle(64, 44, 14, "violet", "ink", 2.5)
        p.shine(59, 39, 4, 3, opacity=0.8)
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.stroke("M74 66 Q90 50 84 28 L78 22", "leg", 3.6)
            p.stroke("M70 68 Q100 64 104 40", "leg", 3.2)
            if ctx:
                ctx.__exit__(None, None, None)
    sparkle(p, 94, 30, 6)


@glyph
def spire(p, style="ant"):
    """Evolution spire: a tall twisted tower wrapped by a glowing helix."""
    if style == "ant":
        ground(p, 106)
        p.path("M40 108 Q48 80 54 50 Q58 26 64 12 Q70 26 74 50 Q80 80 88 108 Z", "earth", "ink", 3)
        for y in (88, 70, 52, 36):
            hw = 20 - (100 - y) * 0.18
            p.stroke(f"M{f(64 - hw)} {y} Q64 {y + 5} {f(64 + hw)} {y}", "~earth_dark", 1.8, outline=False, opacity=0.7)
        helix(p, 64, 24, 96, amp=18, turns=1.2, a="accent", b="acid", rungs=False)
    else:
        web(p, 64, 50, 54, spokes=8, rings=3, color="~silk_line", width=1.0)
        p.path("M50 110 Q58 80 60 50 Q61 30 64 14 Q67 30 68 50 Q70 80 78 110 Z", "silk", "ink", 2.5)
        for y in (96, 78, 60, 42):
            p.stroke(f"M54 {y + 8} Q64 {y} 74 {y - 4}", "~#7aa8a4", 2, outline=False, opacity=0.8)
        helix(p, 64, 26, 100, amp=14, turns=1.6, a="accent", b="violet", rungs=False)
    p.circle(64, 16, 7, "accent", "ink", 2)
    sparkle(p, 64, 16, 10)


@glyph
def spitter_tower(p):
    """Defensive tower: a tall conical mound with an acid glob on top."""
    ground(p, 106)
    p.path("M30 108 Q44 70 52 40 L76 40 Q84 70 98 108 Z", "earth", "ink", 3)
    for y, w in ((90, 30), (70, 22), (54, 16)):
        arch(p, 64, y, 8, 9, "hole")
        p.stroke(f"M{64 - w} {y + 6} Q64 {y + 10} {64 + w} {y + 6}", "~earth_dark", 1.6, outline=False, opacity=0.6)
    p.path("M46 42 Q64 30 82 42 Q76 48 64 46 Q52 48 46 42 Z", "earth_dark", "ink", 2.5)
    p.circle(64, 28, 12, "acid", "ink", 2.5)
    p.circle(64, 28, 18, "~acid_glow", None, 0, opacity=0.3)
    p.shine(60, 24, 3.5, 2.5, opacity=0.8)
    for a in (-150, -110, -70, -30):
        x, y = polar(64, 28, 20, a)
        droplet(p, x, y, 0.22, "acid", shine=False)


@glyph
def tunnel(p, style="plain"):
    """A dug tunnel entrance; the yellow variants add a rim or links."""
    if style == "network":
        ground(p, 60, "earth")
        spots = ((32, 98), (96, 98), (64, 62))
        for a, b in ((spots[0], spots[2]), (spots[1], spots[2]), (spots[0], spots[1])):
            p.stroke(f"M{a[0]} {a[1]} L{b[0]} {b[1]}", "earth_dark", 9)
            p.stroke(f"M{a[0]} {a[1]} L{b[0]} {b[1]}", "accent", 3.2, outline=False)
        for x, y in spots:
            hole(p, x, y, 16, 7, "earth")
            p.ellipse(x, y, 22, 11, "none", "accent", 2.4)
        return
    ground(p, 64, "earth")
    hole(p, 64, 88, 30, 13, "earth" if style != "stone" else "stone")
    if style == "plain":
        for x in (34, 94):
            p.rect(x - 4, 60, 8, 32, "wood", "ink", 2, rx=1)
        p.rect(26, 56, 76, 8, "wood", "ink", 2, rx=2)
    elif style == "mouth":
        # Sulphur rim and an arrow climbing out.
        p.ellipse(64, 88, 36, 17, "none", "accent", 3.2)
        p.poly([(56, 92), (56, 62), (46, 62), (64, 40), (82, 62), (72, 62), (72, 92)], "accent", "ink", 2.5)
    elif style == "stone":
        p.path("M22 92 L22 66 Q64 24 106 66 L106 92 L92 92 L92 70 Q64 44 36 70 L36 92 Z", "stone", "ink", 3)
        for x, y in ((28, 70), (40, 52), (64, 42), (88, 52), (100, 70)):
            p.circle(x, y, 4, "~leaf", None, 0, opacity=0.8)
    elif style == "silk":
        # A silk funnel spun around the mouth, seen at a slant.
        with p.group("translate(0 88) scale(1 0.42) translate(0 -88)"):
            web(p, 64, 88, 54, spokes=12, rings=3, color="silk_line", width=2.4)
        p.ellipse(64, 88, 36, 15, "none", "silk_line", 2.6)
        hole(p, 64, 88, 24, 9, "silk")


# --- spiders ---

@glyph
def web_nest(p):
    """Town hall: a silk funnel dome over a dark lair."""
    ground(p, 104, "earth_dark")
    p.path("M14 106 Q20 46 64 30 Q108 46 114 106 Z", "silk", "ink", 3)
    for i in range(7):
        x = 22 + i * 14
        p.stroke(f"M64 32 Q{x * 0.6 + 25} 70 {x} 104", "~#7aa8a4", 1.6, outline=False, opacity=0.8)
    for y in (54, 74, 92):
        p.stroke(f"M{f(64 - (y - 30) * 1.0)} {y} Q64 {y + 8} {f(64 + (y - 30) * 1.0)} {y}", "~#7aa8a4", 1.4,
                 outline=False, opacity=0.8)
    p.path("M48 106 Q50 80 64 76 Q78 80 80 106 Z", "hole", "ink", 2.2)
    for x in (58, 70):
        p.circle(x, 92, 2.6, "accent", None, 0)


@glyph
def cocoon_larder(p):
    """Supply: cocoons of stored prey hanging from a branch."""
    p.path("M8 26 Q64 14 120 30 L120 38 Q64 24 8 34 Z", "wood", "ink", 2.5)
    for x, y, rx, ry in ((34, 64, 12, 20), (64, 76, 15, 26), (94, 62, 11, 18)):
        p.line(x, 28, x, y - ry, "silk_line", 1.8, outline=False)
        p.ellipse(x, y, rx, ry, "silk", "ink", 2.5)
        for k in (-0.5, 0, 0.5):
            p.stroke(f"M{f(x - rx)} {f(y + ry * k - 4)} Q{f(x)} {f(y + ry * k + 6)} {f(x + rx)} {f(y + ry * k - 2)}",
                     "~#7aa8a4", 1.4, outline=False, opacity=0.9)
        p.shine(x - rx * 0.4, y - ry * 0.4, rx * 0.2, ry * 0.2, opacity=0.8)


@glyph
def silk_loom(p):
    """Loom frame strung with silk threads and a full spool."""
    p.rect(22, 22, 8, 88, "wood", "ink", 2.2, rx=2)
    p.rect(98, 22, 8, 88, "wood", "ink", 2.2, rx=2)
    p.rect(18, 22, 92, 9, "wood", "ink", 2.2, rx=2)
    p.rect(18, 92, 92, 9, "wood", "ink", 2.2, rx=2)
    for x in range(36, 96, 8):
        p.line(x, 31, x, 92, "silk_line", 1.6, outline=False)
    for y in (44, 56, 68, 80):
        p.stroke(f"M30 {y} Q64 {y + 4} 98 {y}", "~silk_line", 1.4, outline=False, opacity=0.8)
    p.ellipse(64, 108, 22, 9, "silk", "ink", 2.5)
    p.ellipse(64, 108, 10, 4, "~#7aa8a4", None, 0, opacity=0.8)


@glyph
def venom_den(p):
    """A rock den dripping violet venom."""
    p.path("M10 110 L18 70 Q26 40 52 30 Q76 22 98 40 Q116 58 118 110 Z", "stone", "ink", 3)
    p.path("M40 110 Q40 76 64 70 Q88 76 88 110 Z", "hole", "ink", 2.5)
    p.ellipse(64, 104, 18, 6, "poison", "ink", 2)
    for x, y, s in ((50, 74, 0.38), (78, 76, 0.32), (64, 52, 0.9)):
        droplet(p, x, y, s, "poison")
    for x, y in ((28, 60), (100, 58), (44, 40)):
        p.circle(x, y, 3, "~#000000", None, 0, opacity=0.25)


@glyph
def ambush_burrow(p):
    """A silk-hinged trapdoor, lifted just enough for the eyes underneath."""
    p.path("M10 64 Q64 50 118 64 L118 118 L10 118 Z", "earth", "ink", 2.5)
    for x, y in ((24, 74), (104, 78), (90, 108), (30, 106)):
        p.circle(x, y, 3, "~stone", None, 0, opacity=0.8)
    p.ellipse(64, 90, 40, 16, "hole", "ink", 3)
    for x, r in ((50, 2.8), (58, 3.8), (70, 3.8), (78, 2.8)):
        p.circle(x, 96, r + 3, "~eye", None, 0, opacity=0.35)
        p.circle(x, 96, r, "eye", "ink", 1)
    # Lid, tilted up from the back rim, edged with silk.
    p.ellipse(64, 74, 42, 17, "earth_dark", "ink", 3, rot=-4)
    p.ellipse(64, 72, 35, 12, "earth", "ink", 1.6, rot=-4)
    p.ellipse(64, 74, 42, 17, "none", "~silk_line", 1.4, opacity=0.7, rot=-4)
    for x, y in ((50, 70), (74, 68), (62, 76)):
        p.circle(x, y, 2.6, "~stone", None, 0, opacity=0.8)
    for x in (30, 98):
        p.stroke(f"M{x} 80 Q{x + (6 if x < 64 else -6)} 88 {x} 92", "silk_line", 2)


@glyph
def brood_throne(p):
    """A throne of spider legs cradling egg sacs."""
    p.path("M30 112 L30 58 Q30 22 64 18 Q98 22 98 58 L98 112 Z", "dark_plate", "ink", 3)
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        p.stroke("M92 30 L112 12", "leg", 4)
        p.stroke("M96 50 L120 40", "leg", 4)
        p.stroke("M96 74 L118 78", "leg", 4)
        if ctx:
            ctx.__exit__(None, None, None)
    p.path("M42 112 L42 66 Q42 40 64 36 Q86 40 86 66 L86 112 Z", "violet", "ink", 2.5)
    p.rect(26, 84, 76, 12, "dark_plate", "ink", 2.5, rx=3)
    for x, y in ((52, 66), (64, 58), (76, 66), (58, 74), (70, 74)):
        egg(p, x, y, 6, 7, fill="silk")
    p.circle(64, 26, 4, "red", "ink", 1.5)


@glyph
def obelisk(p):
    """Spider shrine: a stone obelisk with a glowing spider sigil."""
    rays(p, 64, 56, 18, 56, 10, "~violet", 3, opacity=0.4)
    p.rect(26, 100, 76, 12, "stone", "ink", 2.5, rx=2)
    p.poly([(46, 100), (50, 30), (64, 14), (78, 30), (82, 100)], "stone", "ink", 3)
    p.poly([(64, 14), (78, 30), (82, 100), (64, 100)], "~#000000", None, 0, opacity=0.2)
    p.circle(64, 60, 6, "violet", "ink", 1.6)
    p.circle(64, 72, 8, "violet", "ink", 1.6)
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        for y, dy in ((58, -8), (64, -2), (70, 4), (76, 10)):
            p.stroke(f"M68 {y} L76 {y + dy - 2} L78 {y + dy + 6}", "violet", 2, outline=False)
        if ctx:
            ctx.__exit__(None, None, None)


@glyph
def web_trap(p):
    """Trap: a low web stretched between stones, with a venom-bursting sac."""
    web(p, 64, 66, 50, spokes=12, rings=5, color="silk_line", width=1.8)
    for x, y in ((18, 100), (110, 100), (64, 114), (14, 40), (114, 40)):
        p.circle(x, y, 7, "stone", "ink", 2)
    p.circle(64, 66, 11, "poison", "ink", 2.5)
    p.shine(60, 62, 3, 2.4, opacity=0.8)
    for a in (-60, 30, 120, 210):
        x, y = polar(64, 66, 17, a)
        p.poly([(x, y), *[polar(x, y, 6, a + d) for d in (150, 210)]], "~poison", None, 0, opacity=0.8)
