"""Creature glyphs: ants, beetle, bee and spiders, plus the two heroes and
their forms. Parameters pick the variant so every unit has its own
silhouette (the generator refuses two icons with the same glyph+params)."""

from __future__ import annotations

from glyphs_common import (crown, droplet, egg, flame, glyph, mirrored, place, plus, rays, sparkle, speed_lines,
                           web)
from svg import f, polar, smooth, sym

# --- ants ---

MANDIBLES = {
    # spread, length, teeth
    "tiny": (4, 10, 0),
    "small": (10, 17, 1),
    "big": (18, 25, 2),
    "huge": (26, 30, 3),
}

EGGSHELL = ("M28 98 L34 88 L42 97 L50 86 L58 97 L66 86 L74 97 L82 86 L90 97 L96 88 L100 98 "
            "Q102 124 64 124 Q26 124 28 98 Z")


def _mandible(p, kind):
    spread, length, teeth = MANDIBLES[kind]
    tip = (66, 86 + length)
    outer = (78 + spread, 82 + length * 0.3)
    inner = (74 + spread * 0.25, 86 + length * 0.6)
    d = (f"M78 78 Q{f(outer[0])} {f(outer[1])} {f(tip[0])} {f(tip[1])} "
         f"Q{f(inner[0])} {f(inner[1])} 68 86 Z")
    p.path(d, "mandible", "ink", 2.5)
    for i in range(teeth):
        t = 0.3 + i * 0.22
        # Points on the inner curve, teeth pointing inward.
        x = (1 - t) ** 2 * 68 + 2 * (1 - t) * t * inner[0] + t * t * tip[0]
        y = (1 - t) ** 2 * 86 + 2 * (1 - t) * t * inner[1] + t * t * tip[1]
        p.poly([(x + 1, y - 3), (x - 5, y), (x + 1, y + 3)], "mandible", "ink", 1.4)
    p.shine(76 + spread * 0.5, 84 + length * 0.2, 2, 5, rot=-30, opacity=0.5)


def _antenna(p, droop=0.0):
    d = smooth([(70, 36), (78, 22 + droop), (90, 16 + droop), (104, 22 + droop * 1.5), (110, 34 + droop * 2)], closed=False)
    p.stroke(d, "leg", 3.2)
    x, y = 110, 34 + droop * 2
    p.circle(x, y, 2.6, "leg", "ink", 1.5)


@glyph
def ant_head(p, mandibles="small", spikes=0, crest=False, prop="none", size=1.0, eyes="eye", droop=0.0, collar=False):
    """Front portrait of an ant head: the workhorse of the ant icons."""
    with place(p, 64, 56 + (1 - size) * 12, size):
        if collar:
            # Royal mantle under the head.
            p.blob(sym([(64, 78), (92, 80), (110, 96), (104, 112), (64, 116)]), "cloth", "ink", 2.5)
            p.stroke("M30 100 Q64 92 98 100", "~gold", 3, outline=False)
        for side in (False, True):
            if side:
                with mirrored(p):
                    _antenna(p, droop)
            else:
                _antenna(p, droop)
        for i in range(spikes):
            ang = -60 + i * (50 / max(1, spikes - 1)) if spikes > 1 else -40
            for side in (1, -1):
                bx, by = polar(64, 62, 30, (ang if side > 0 else 180 - ang))
                tx, ty = polar(64, 62, 46, (ang - 6 if side > 0 else 180 - ang + 6))
                ox, oy = polar(64, 62, 30, (ang - 16 if side > 0 else 180 - ang + 16))
                p.poly([(bx, by), (tx, ty), (ox, oy)], "dark", "ink", 2)
        head = sym([(64, 30), (80, 32), (92, 42), (96, 56), (92, 72), (82, 84), (70, 92), (64, 93)])
        p.blob(head, "body", "ink", 3)
        p.blob(sym([(64, 70), (74, 72), (79, 82), (71, 89), (64, 90)]), "dark", "ink", 1.6)
        _mandible(p, mandibles)
        with mirrored(p):
            _mandible(p, mandibles)
        if crest:
            p.blob(sym([(64, 26), (70, 30), (72, 50), (66, 62), (64, 63)]), "dark", "ink", 2)
        p.line(64, 38, 64, 66, "~#000000", 1.6, outline=False, opacity=0.35)
        p.shine(52, 41, 13, 6, rot=-18, opacity=0.4)
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.ellipse(84, 55, 7.5, 10, eyes, "ink", 2, rot=-15)
            p.shine(82, 51, 2.4, 3.4, rot=-15, opacity=0.85)
            if ctx:
                ctx.__exit__(None, None, None)
        if prop == "crumb":
            # A leaf cutting carried in the mandibles.
            p.path("M44 112 Q60 92 88 98 Q74 118 44 112 Z", "leaf", "ink", 2.4)
            p.stroke("M48 110 Q66 102 84 99", "~#2a6a10", 1.4, outline=False)
        elif prop == "nursedrop":
            # A drop of healing brood fluid between the mandibles, and a nurse's plus.
            droplet(p, 64, 106, 0.8, "heal")
            plus(p, 64, 46, 0.42, "white")
        elif prop == "eggshell":
            p.path(EGGSHELL, "egg", "ink", 2.5)
            p.stroke("M40 110 L48 104 L46 116 M84 106 L90 112", "~egg_dark", 1.4, outline=False)


@glyph
def ant_side(p, gaster="plain", legs="walk", palette_hint="", length=1.0):
    """Side view of a whole ant facing right (spitters, runner)."""
    run = legs == "run"
    big = gaster in ("acid", "fire", "jelly")
    gx, gy, grx, gry = (38, 70, 23, 19) if big else (40, 66, 17 * length, 12)
    # Far legs (behind the body).
    legs_far = [((66, 64), (76, 84), (86, 96)), ((62, 64), (56, 84), (60, 98)), ((58, 64), (42, 82), (34, 96))]
    legs_near = [((70, 66), (86, 80), (98, 94)), ((64, 67), (62, 86), (70, 100)), ((58, 66), (46, 86), (40, 102))]
    if run:
        legs_far = [((66, 64), (88, 74), (104, 82)), ((62, 64), (58, 84), (70, 98)), ((58, 64), (36, 76), (20, 84))]
        legs_near = [((70, 66), (84, 86), (96, 102)), ((64, 67), (54, 84), (42, 98)), ((58, 66), (40, 90), (30, 104))]
    for a, b, c in legs_far:
        p.stroke(f"M{a[0]} {a[1]} L{b[0]} {b[1]} L{c[0]} {c[1]}", "dark", 3.4)
    # Gaster.
    if gaster == "acid":
        p.ellipse(gx, gy, grx, gry, "acid", "ink", 3, rot=-12)
        p.ellipse(gx - 4, gy - 4, grx * 0.55, gry * 0.5, "~acid_glow", None, 0, opacity=0.55, rot=-12)
        for bx, by, br in ((30, 64, 3.2), (44, 74, 2.4), (36, 78, 1.8), (46, 62, 1.6)):
            p.circle(bx, by, br, "~#f4ffb0", None, 0, opacity=0.8)
        droplet(p, 16, 92, 0.42, "acid")
    elif gaster == "jelly":
        p.ellipse(gx, gy, grx, gry, "jelly", "ink", 3, rot=-12)
        p.ellipse(gx - 4, gy - 4, grx * 0.55, gry * 0.5, "~glow", None, 0, opacity=0.6, rot=-12)
        for a in (200, 250, 300):
            x, y = polar(gx, gy, gry + 10, a)
            plus(p, x, y, 0.28, "heal")
    elif gaster == "fire":
        p.ellipse(gx, gy, grx, gry, "fire", "ink", 3, rot=-12)
        p.ellipse(gx - 3, gy - 2, grx * 0.5, gry * 0.45, "~fire_core", None, 0, opacity=0.7, rot=-12)
        flame(p, 24, 52, 0.42)
        flame(p, 44, 50, 0.32)
    else:
        p.ellipse(gx, gy, grx, gry, "body", "ink", 3, rot=-10)
        for k in (-0.35, 0.15):
            x = gx + grx * k
            p.stroke(f"M{f(x)} {f(gy - gry * 0.9)} Q{f(x + 4)} {f(gy)} {f(x)} {f(gy + gry * 0.9)}", "~dark", 1.8,
                     outline=False, opacity=0.6)
    p.shine(gx - grx * 0.3, gy - gry * 0.45, grx * 0.35, gry * 0.22, rot=-12, opacity=0.45)
    # Petiole, thorax, head.
    p.ellipse(56, 64, 5, 5, "dark", "ink", 2.2)
    p.ellipse(68, 60, 12, 7.5, "body", "ink", 2.5, rot=-14)
    p.blob([(80, 50), (92, 42), (104, 44), (110, 54), (106, 64), (92, 66), (82, 60)], "body", "ink", 2.8)
    p.ellipse(97, 50, 4.5, 5.5, "eye", "ink", 1.8)
    p.shine(96, 48, 1.4, 2, opacity=0.9)
    p.stroke("M96 44 Q98 30 110 24 Q116 22 118 30", "leg", 2.8)
    p.path("M106 60 Q118 62 116 72 Q112 66 104 66 Z", "dark", "ink", 2)
    for a, b, c in legs_near:
        p.stroke(f"M{a[0]} {a[1]} L{b[0]} {b[1]} L{c[0]} {c[1]}", "leg", 3.6)
    if run:
        speed_lines(p, 30, 46, 3, 22, 8)


@glyph
def beetle_front(p, horn="rhino"):
    """Rhino beetle head-on: domed pronotum, one huge curved horn."""
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        for a, b, c in (((88, 70), (108, 60), (116, 76)), ((92, 82), (112, 86), (116, 104)), ((86, 92), (100, 104), (96, 116))):
            p.stroke(f"M{a[0]} {a[1]} L{b[0]} {b[1]} L{c[0]} {c[1]}", "leg", 4.2)
            p.poly([(b[0] - 2, b[1] - 2), (b[0] + 5, b[1] - 8), (b[0] + 3, b[1] + 1)], "leg", "ink", 1.2)
        if ctx:
            ctx.__exit__(None, None, None)
    p.blob(sym([(64, 40), (84, 42), (100, 56), (102, 76), (92, 92), (64, 98)]), "body", "ink", 3)
    p.shine(50, 54, 15, 8, rot=-20, opacity=0.5)
    p.blob(sym([(64, 86), (78, 88), (84, 98), (76, 108), (64, 110)]), "dark", "ink", 2.5)
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        p.ellipse(78, 97, 4, 5, "eye", "ink", 1.6)
        if ctx:
            ctx.__exit__(None, None, None)
    # The horn: rises from the head and hooks forward at the tip.
    p.path("M57 100 C54 70 56 40 62 20 C66 12 76 12 78 20 C72 22 70 26 70 34 C70 56 72 80 71 100 Z",
           "dark", "ink", 3)
    p.path("M60 96 C58 70 60 44 64 26", "none", "~#ffffff", 2.2, opacity=0.35)
    p.poly([(62, 44), (52, 36), (60, 52)], "dark", "ink", 1.8)


@glyph
def bee(p, pose="stinger"):
    """Bee in three-quarter view: wings, striped abdomen, stinger."""
    p.ellipse(56, 34, 26, 12, "wing", "ink", 2, opacity=0.8, rot=-30)
    p.ellipse(76, 32, 20, 10, "wing", "ink", 2, opacity=0.8, rot=-60)
    p.stroke("M44 42 Q56 30 74 24", "~#ffffff", 1.2, outline=False, opacity=0.7)
    # Abdomen with bands.
    with p.group("rotate(28 46 74)"):
        p.ellipse(46, 74, 26, 18, "body", "ink", 3)
        for x in (36, 50):
            p.path(f"M{x} 57 Q{x + 6} 74 {x} 91 L{x + 7} 91 Q{x + 13} 74 {x + 7} 57 Z", "dark", None, 0)
        p.ellipse(46, 74, 26, 18, "none", "ink", 3)
        p.poly([(20, 72), (6, 76), (20, 80)], "dark", "ink", 2)
    p.shine(54, 66, 8, 4, rot=28, opacity=0.5)
    # Fuzzy thorax and head.
    p.circle(76, 58, 15, "body", "ink", 3)
    for i in range(10):
        x, y = polar(76, 58, 15, i * 36)
        p.line(x, y, *polar(76, 58, 18.5, i * 36), "body", 2, outline=False)
    p.circle(98, 64, 11, "dark", "ink", 2.5)
    p.ellipse(101, 62, 4, 6, "eye", "ink", 1.5, rot=15)
    p.stroke("M100 54 Q104 40 114 36", "leg", 2.4)
    for a, b in (((70, 72), (66, 92)), ((78, 74), (80, 96)), ((86, 70), (94, 88))):
        p.stroke(f"M{a[0]} {a[1]} L{b[0]} {b[1]}", "leg", 3)


# --- spiders ---

SPIDER_LEGS = [  # right side: hip, knee, foot
    ((78, 54), (100, 30), (116, 54)),
    ((80, 62), (108, 44), (120, 78)),
    ((80, 70), (106, 64), (116, 100)),
    ((76, 78), (96, 82), (102, 116)),
]


def _spider_legs(p, fur=False, bands=False, reach=1.0):
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        for hip, knee, foot in SPIDER_LEGS:
            k = (64 + (knee[0] - 64) * reach, knee[1])
            ft = (64 + (foot[0] - 64) * reach, foot[1])
            p.stroke(f"M{hip[0]} {hip[1]} L{f(k[0])} {f(k[1])} L{f(ft[0])} {f(ft[1])}", "leg", 5.2 if fur else 4.2)
            if bands:
                p.circle(k[0], k[1], 3.6, "accent", "ink", 1.4)
            if fur:
                for t in (0.3, 0.6):
                    for a, b in ((hip, k), (k, ft)):
                        x = a[0] + (b[0] - a[0]) * t
                        y = a[1] + (b[1] - a[1]) * t
                        p.line(x, y, x + 4, y - 4, "leg", 1.6, outline=False)
        if ctx:
            ctx.__exit__(None, None, None)


def _spider_eyes(p, big_front=6.0, glow=False):
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        p.circle(70, 56, big_front, "eye", "ink", 1.8)
        p.circle(76, 47, big_front * 0.55, "eye", "ink", 1.4)
        p.circle(68, 45, big_front * 0.42, "eye", "ink", 1.2)
        p.circle(81, 58, big_front * 0.42, "eye", "ink", 1.2)
        p.shine(68.5, 54, big_front * 0.35, big_front * 0.35, opacity=0.9)
        if glow:
            p.circle(70, 56, big_front + 3, "~eye", None, 0, opacity=0.25)
        if ctx:
            ctx.__exit__(None, None, None)


@glyph
def spider_face(p, fangs="small", fur=False, bands=False, size=1.0, eye=6.0, prop="none", tiara=0, venom=False):
    """Front portrait of a spider: eight eyes, chelicerae, fangs, legs."""
    with place(p, 64, 64 + (1 - size) * 10, size):
        _spider_legs(p, fur, bands)
        body = sym([(64, 38), (77, 40), (86, 52), (86, 66), (80, 78), (70, 84), (64, 85)])
        if fur:
            # Jagged hairy outline.
            pts = []
            for i in range(28):
                a = i * 360 / 28
                r = 23 + (3 if i % 2 else 0)
                pts.append(polar(64, 61, r, a))
            p.poly(pts, "body", "ink", 2.5)
        p.blob(body, "body", "ink", 3)
        p.shine(56, 45, 9, 5, rot=-20, opacity=0.4)
        if tiara:
            for i in range(tiara):
                x = 64 + (i - (tiara - 1) / 2) * 7
                h = 16 - abs(i - (tiara - 1) / 2) * 4
                p.poly([(x - 3.5, 42), (x, 42 - h), (x + 3.5, 42)], "gold", "ink", 1.6)
            p.circle(64, 40, 3, "red", "ink", 1.2)
        _spider_eyes(p, eye, glow=tiara > 0)
        # Pedipalps.
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.stroke("M78 76 Q90 84 86 96", "leg", 3.6)
            if ctx:
                ctx.__exit__(None, None, None)
        flen = {"small": 10, "big": 16, "huge": 22}[fangs]
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.ellipse(70, 84, 7, 10, "dark", "ink", 2.2)
            p.path(f"M66 90 Q64 {94 + flen * 0.6} {f(70 - flen * 0.35)} {94 + flen} Q72 {94 + flen * 0.5} 74 90 Z",
                   "steel" if fangs == "huge" else "dark", "ink", 2)
            if ctx:
                ctx.__exit__(None, None, None)
        if venom:
            droplet(p, 59, 108 + flen * 0.3, 0.32, "poison", shine=False)
        if prop == "cocoon":
            p.circle(64, 108, 16, "~heal", None, 0, opacity=0.35)
            p.ellipse(64, 106, 10, 14, "silk", "ink", 2.2)
            p.stroke("M55 100 Q64 106 73 100 M55 108 Q64 114 73 108", "~#7aa8a4", 1.4, outline=False)
            plus(p, 82, 92, 0.3, "heal")
        if prop == "silkball":
            p.circle(64, 104, 9, "silk", "ink", 2)
            p.stroke("M56 100 Q64 108 72 100 M57 108 Q64 98 71 109", "~#9ac8c4", 1.4, outline=False)
        elif prop == "eggshell":
            p.path(EGGSHELL, "egg", "ink", 2.5)
            p.stroke("M40 110 L48 104 L46 116 M84 106 L90 112", "~egg_dark", 1.4, outline=False)


@glyph
def spider_top(p, marking="hourglass", thread=False, legs_len=1.0, slim=False):
    """Top-down spider: long legs radiating from a small cephalothorax."""
    if thread:
        p.line(64, 4, 64, 40, "silk_line", 1.8, outline=False)
        web(p, 64, 26, 46, spokes=10, rings=3, color="~silk_line", width=1.1)
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        for i, (ang, bend) in enumerate(((-60, -30), (-25, -10), (10, 15), (40, 45))):
            hip = polar(64, 46, 9, ang)
            knee = polar(64, 46, 30 * legs_len, ang + bend * 0.2 - 10)
            foot = polar(64, 46, 50 * legs_len, ang + bend * 0.6)
            p.stroke(f"M{f(hip[0])} {f(hip[1])} L{f(knee[0])} {f(knee[1])} L{f(foot[0])} {f(foot[1])}", "leg", 3.6)
        if ctx:
            ctx.__exit__(None, None, None)
    arx, ary = (14, 20) if slim else (22, 26)
    p.ellipse(64, 78, arx, ary, "body", "ink", 3)
    p.shine(57, 66, arx * 0.4, ary * 0.25, rot=-25, opacity=0.5)
    if marking == "hourglass":
        p.poly([(56, 70), (72, 70), (64, 80)], "red", "ink", 1.6)
        p.poly([(64, 80), (72, 92), (56, 92)], "red", "ink", 1.6)
    elif marking == "cross":
        plus(p, 64, 80, 0.55, "heal")
        p.stroke(f"M{64 - arx} 70 Q64 76 {64 + arx} 70 M{64 - arx} 88 Q64 94 {64 + arx} 88", "~silk_line", 2,
                 outline=False, opacity=0.8)
    elif marking == "chevrons":
        for y in (68, 78, 88):
            p.stroke(f"M{64 - arx * 0.5} {y} L64 {y + 5} L{64 + arx * 0.5} {y}", "accent", 2.4, outline=False)
    p.ellipse(64, 46, 12, 12, "body", "ink", 2.5)
    for x in (59, 64, 69):
        p.circle(x, 39, 1.8, "eye", None, 0)
    p.ellipse(64, 34, 6, 4, "dark", "ink", 1.6)


@glyph
def trapdoor_peek(p, lid=True):
    """Spider eyes glowing under a half-open trapdoor."""
    p.path("M10 84 Q40 74 64 76 Q92 74 118 84 L118 118 L10 118 Z", "earth", "ink", 2.5)
    p.ellipse(64, 86, 34, 12, "hole", "ink", 2.5)
    # Front legs hooked over the rim.
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        p.stroke("M78 88 Q88 70 98 72 L104 86", "leg", 4.2)
        p.stroke("M72 90 Q78 74 86 74 L90 84", "leg", 3.6)
        if ctx:
            ctx.__exit__(None, None, None)
    for x, r in ((52, 3), (58, 4.2), (70, 4.2), (76, 3)):
        p.circle(x, 86, r + 2.5, "~eye", None, 0, opacity=0.3)
        p.circle(x, 86, r, "eye", "ink", 1)
    if lid:
        # The lid stands open on its silk hinge at the left rim.
        p.ellipse(40, 56, 32, 11, "earth_dark", "ink", 3, rot=-68)
        p.ellipse(42, 56, 25, 6.5, "earth", "ink", 1.6, rot=-68)
        p.ellipse(42, 56, 25, 6.5, "none", "~silk_line", 1.6, opacity=0.8, rot=-68)
        for x, y in ((38, 44), (46, 60), (36, 70)):
            p.circle(x, y, 2.2, "~stone", None, 0, opacity=0.7)


# --- heroes ---

@glyph
def queen(p, form="base"):
    """The Queen Ant: crowned ant head; wings at the hybrid form, a radiant
    great crown and mantle at the apex form. Holds an egg."""
    if form == "apex":
        rays(p, 64, 52, 20, 60, 16, "~glow", 4, opacity=0.35)
    if form in ("hybrid", "apex"):
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.ellipse(94, 52, 30, 12, "wing", "ink", 2, opacity=0.8, rot=-35)
            p.ellipse(98, 70, 24, 9, "wing", "ink", 2, opacity=0.75, rot=-10)
            p.stroke("M74 66 Q94 50 116 32", "~#ffffff", 1.2, outline=False, opacity=0.8)
            if ctx:
                ctx.__exit__(None, None, None)
    ant_head(p, mandibles="small" if form == "base" else "big", eyes="accent" if form == "apex" else "eye",
             size=0.86, collar=form == "apex")
    if form == "apex":
        crown(p, 64, 38, 44, 24, gems=True, points=4)
        sparkle(p, 90, 22, 7)
    else:
        crown(p, 64, 38, 30, 16, gems=form == "hybrid", points=3)
    egg(p, 28 if form != "apex" else 24, 98, 10, 13, rot=-15)


@glyph
def matriarch(p, form="base"):
    """The Matriarch Spider: tiara-crowned spider; silk veil and web at the
    hybrid form, crown of egg sacs at the apex form."""
    if form == "hybrid":
        web(p, 64, 56, 58, spokes=12, rings=5, color="~silk_line", width=1.4)
    if form == "apex":
        rays(p, 64, 56, 22, 62, 14, "~violet", 4, opacity=0.4)
        for x, y in ((24, 30), (104, 30), (20, 102), (108, 102)):
            egg(p, x, y, 8, 10, fill="silk", shine=True)
    spider_face(p, fangs="big" if form != "apex" else "huge", size=0.9 if form != "apex" else 0.95,
                tiara=5 if form == "base" else (7 if form == "apex" else 3), eye=6.5,
                venom=form == "hybrid")
    if form == "hybrid":
        p.path("M44 36 Q64 26 84 36 Q74 44 64 42 Q54 44 44 36 Z", "silk", "ink", 1.6, opacity=0.8)

