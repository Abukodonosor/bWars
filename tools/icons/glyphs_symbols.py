"""Symbol glyphs: abilities, orders, resources, buffs and UI marks."""

from __future__ import annotations

from glyphs_common import (GLYPHS, arrow, crown, crystal, curved_arrow, droplet, egg, flame, glyph, heart, helix, hole,
                           mirrored, place, plus, rays, shield, sparkle, speed_lines, sword, waves, web)
from svg import f, polar, star, sym


# --- small emblems shared by abilities and buffs ---

def _eye(p, cx, cy, s=1.0, open_=True, fill="accent"):
    d = (f"M{f(cx - 30 * s)} {f(cy)} Q{f(cx)} {f(cy - 26 * s)} {f(cx + 30 * s)} {f(cy)} "
         f"Q{f(cx)} {f(cy + 26 * s)} {f(cx - 30 * s)} {f(cy)} Z")
    if open_:
        p.path(d, "white", "ink", 2.5)
        p.circle(cx, cy, 11 * s, fill, "ink", 2)
        p.ellipse(cx, cy, 3 * s, 9 * s, "black", None, 0)
        p.shine(cx - 4 * s, cy - 4 * s, 2.5 * s, 2 * s, opacity=0.9)
    else:
        p.stroke(f"M{f(cx - 30 * s)} {f(cy)} Q{f(cx)} {f(cy + 22 * s)} {f(cx + 30 * s)} {f(cy)}", "white", 4)
        for i in range(-2, 3):
            x, y = cx + i * 11 * s, cy + 10 * s - abs(i) * 3 * s
            p.line(x, y, x + i * 2 * s, y + 9 * s, "white", 2.6)


def _fang(p, cx, cy, s=1.0, fill="steel"):
    p.path(f"M{f(cx - 12 * s)} {f(cy - 24 * s)} Q{f(cx + 14 * s)} {f(cy - 20 * s)} {f(cx + 10 * s)} {f(cy - 6 * s)} "
           f"Q{f(cx + 4 * s)} {f(cy + 14 * s)} {f(cx - 8 * s)} {f(cy + 28 * s)} Q{f(cx - 2 * s)} {f(cy + 6 * s)} "
           f"{f(cx - 12 * s)} {f(cy - 24 * s)} Z", fill, "ink", 2.5)
    p.shine(cx + 2 * s, cy - 10 * s, 2.5 * s, 8 * s, rot=25, opacity=0.6)


def _boot(p, cx, cy, s=1.0, fill="wood"):
    p.path(f"M{f(cx - 12 * s)} {f(cy - 24 * s)} L{f(cx + 8 * s)} {f(cy - 24 * s)} L{f(cx + 8 * s)} {f(cy + 4 * s)} "
           f"Q{f(cx + 26 * s)} {f(cy + 6 * s)} {f(cx + 26 * s)} {f(cy + 18 * s)} L{f(cx - 14 * s)} {f(cy + 18 * s)} Z",
           fill, "ink", 2.5)
    p.rect(cx - 14 * s, cy - 26 * s, 24 * s, 7 * s, "gold", "ink", 2, rx=2)
    p.rect(cx - 15 * s, cy + 14 * s, 42 * s, 6 * s, "earth_dark", "ink", 2, rx=2)


def _wing(p, cx, cy, s=1.0):
    pts = [(cx - 20 * s, cy + 14 * s), (cx - 14 * s, cy - 8 * s), (cx + 4 * s, cy - 22 * s), (cx + 28 * s, cy - 26 * s),
           (cx + 18 * s, cy - 12 * s), (cx + 26 * s, cy - 8 * s), (cx + 12 * s, cy + 2 * s), (cx + 18 * s, cy + 8 * s),
           (cx, cy + 12 * s)]
    p.blob(pts, "wing", "ink", 2.5, tension=0.6)
    for k in (0.3, 0.6):
        p.line(cx - 16 * s, cy + 12 * s, cx + (28 * k + 2) * s, cy - (26 * k + 4) * s, "~#7aa8c8", 1.4, outline=False)


def _snail(p, cx, cy, s=1.0):
    p.path(f"M{f(cx - 30 * s)} {f(cy + 16 * s)} Q{f(cx - 34 * s)} {f(cy - 2 * s)} {f(cx - 24 * s)} {f(cy + 2 * s)} "
           f"L{f(cx + 28 * s)} {f(cy + 12 * s)} L{f(cx + 28 * s)} {f(cy + 18 * s)} Z", "fungus", "ink", 2.2)
    p.circle(cx + 4 * s, cy - 2 * s, 18 * s, "earth", "ink", 2.5)
    p.stroke(f"M{f(cx + 4 * s)} {f(cy - 2 * s)} m-8 0 a8 8 0 1 1 8 8 a4 4 0 1 1 -4 -4", "~earth_dark", 2.2,
             outline=False)
    p.line(cx - 28 * s, cy + 2 * s, cx - 32 * s, cy - 12 * s, "fungus", 2)


def _skull(p, cx, cy, s=1.0, fill="white"):
    p.blob(sym([(cx, cy - 18 * s), (cx + 14 * s, cy - 14 * s), (cx + 17 * s, cy), (cx + 10 * s, cy + 10 * s),
                (cx + 8 * s, cy + 18 * s), (cx, cy + 18 * s)], cx), fill, "ink", 2.5)
    for side in (-1, 1):
        p.ellipse(cx + side * 7 * s, cy - 1 * s, 4.5 * s, 5.5 * s, "black", None, 0)
    p.poly([(cx, cy + 4 * s), (cx + 3 * s, cy + 9 * s), (cx - 3 * s, cy + 9 * s)], "black", None, 0)


def _cracked_shield(p, cx, cy, s=1.0):
    shield(p, cx, cy, 44 * s, 54 * s, "steel", "gold", boss=False)
    p.path(f"M{f(cx - 2 * s)} {f(cy - 26 * s)} L{f(cx + 5 * s)} {f(cy - 10 * s)} L{f(cx - 4 * s)} {f(cy)} "
           f"L{f(cx + 6 * s)} {f(cy + 12 * s)} L{f(cx)} {f(cy + 26 * s)}", "none", "ink", 3.2)


def _chevrons(p, cx, cy, up=True, n=2, fill="green", s=1.0):
    """Stacked chevrons: pointing up (buff) or down (debuff)."""
    for i in range(n):
        y0 = cy + i * 10 * s
        shape = [(-14, 6), (0, -6), (14, 6), (14, 13), (0, 1), (-14, 13)]
        if not up:
            shape = [(x, 7 - y) for x, y in shape]
        p.poly([(cx + x * s, y0 + y * s) for x, y in shape], fill, "ink", 1.8)


def _bolt(p, cx, cy, s=1.0, fill="gold"):
    p.poly([(cx + 4 * s, cy - 24 * s), (cx - 10 * s, cy + 2 * s), (cx, cy + 2 * s), (cx - 6 * s, cy + 24 * s),
            (cx + 12 * s, cy - 4 * s), (cx + 2 * s, cy - 4 * s)], fill, "ink", 2.2)


def _ant_mini(p, x, y, ang, s=0.5):
    with p.group(f"translate({f(x)} {f(y)}) rotate({f(ang)}) scale({f(s)})"):
        for k in (-1, 1):
            p.line(-6, 0, -10, 9 * k, "ink", 1.6, outline=False)
            p.line(2, 0, 4, 10 * k, "ink", 1.6, outline=False)
        p.ellipse(-10, 0, 7, 5, "body", "ink", 1.4)
        p.ellipse(0, 0, 4, 3, "body", "ink", 1.4)
        p.circle(8, 0, 4, "body", "ink", 1.4)


EMBLEMS = {}


def emblem(fn):
    EMBLEMS[fn.__name__.lstrip("_")] = fn
    return fn


@emblem
def _e_eye(p, cx, cy, s):
    _eye(p, cx, cy, s * 0.9, True, "accent")


@emblem
def _e_eye_closed(p, cx, cy, s):
    _eye(p, cx, cy, s * 0.9, False)


@emblem
def _e_howl(p, cx, cy, s):
    _fang(p, cx - 10 * s, cy + 2 * s, s * 0.7)
    waves(p, cx - 6 * s, cy, 18 * s, 3, 9 * s, -45, 45)


@emblem
def _e_webplate(p, cx, cy, s):
    shield(p, cx, cy, 46 * s, 56 * s, "silk", "steel", boss=False)
    web(p, cx, cy - 2 * s, 18 * s, 8, 2, "~#5a8a88", 1.3)


@emblem
def _e_brood(p, cx, cy, s):
    heart(p, cx, cy, 1.1 * s)
    plus(p, cx + 16 * s, cy - 16 * s, 0.5 * s, "heal")


@emblem
def _e_trail(p, cx, cy, s):
    for i, (x, y) in enumerate(((-26, 22), (-12, 8), (4, 14), (18, 0), (28, -16))):
        p.ellipse(cx + x * s, cy + y * s, 5 * s, 3.5 * s, "heal", "ink", 1.4, rot=-30)
    _boot(p, cx + 4 * s, cy - 6 * s, 0.6 * s, "heal")


@emblem
def _e_carapace(p, cx, cy, s):
    shield(p, cx, cy + 4 * s, 46 * s, 54 * s, "dark_plate", "gold")
    crown(p, cx, cy - 18 * s, 24 * s, 12 * s, gems=True)


@emblem
def _e_armor_up(p, cx, cy, s):
    shield(p, cx - 4 * s, cy, 40 * s, 50 * s, "steel", "gold")
    _chevrons(p, cx + 22 * s, cy - 8 * s, True, 2, "green", 0.8 * s)


@emblem
def _e_armor_down(p, cx, cy, s):
    _cracked_shield(p, cx - 4 * s, cy, s * 0.95)
    _chevrons(p, cx + 22 * s, cy, False, 2, "red", 0.8 * s)


@emblem
def _e_attack_speed_up(p, cx, cy, s):
    sword(p, cx - 18 * s, cy + 24 * s, 52 * s, -60)
    speed_lines(p, cx + 4 * s, cy + 16 * s, 2, 18 * s, 8 * s)
    _chevrons(p, cx + 20 * s, cy - 8 * s, True, 2, "green", 0.8 * s)


@emblem
def _e_attack_speed_down(p, cx, cy, s):
    sword(p, cx - 18 * s, cy + 24 * s, 52 * s, -60)
    _chevrons(p, cx + 20 * s, cy - 4 * s, False, 2, "red", 0.8 * s)


@emblem
def _e_damage_up(p, cx, cy, s):
    sword(p, cx, cy + 28 * s, 60 * s, -90)
    plus(p, cx + 22 * s, cy - 14 * s, 0.6 * s, "green")


@emblem
def _e_damage_down(p, cx, cy, s):
    sword(p, cx, cy + 28 * s, 60 * s, -90)
    p.rect(cx + 10 * s, cy - 18 * s, 24 * s, 9 * s, "red", "ink", 2, rx=2)


@emblem
def _e_regen_up(p, cx, cy, s):
    heart(p, cx - 4 * s, cy + 2 * s, 1.1 * s)
    plus(p, cx + 20 * s, cy - 16 * s, 0.5 * s, "heal")


@emblem
def _e_regen_down(p, cx, cy, s):
    heart(p, cx - 4 * s, cy + 2 * s, 1.1 * s, "steel")
    p.rect(cx + 8 * s, cy - 20 * s, 24 * s, 8 * s, "red", "ink", 2, rx=2)


@emblem
def _e_haste(p, cx, cy, s):
    _boot(p, cx - 2 * s, cy + 4 * s, 0.9 * s, "wood")
    _wing(p, cx - 18 * s, cy - 8 * s, 0.6 * s)
    speed_lines(p, cx - 16 * s, cy + 12 * s, 3, 16 * s, 8 * s)


@emblem
def _e_slow(p, cx, cy, s):
    _snail(p, cx, cy, s)


@emblem
def _e_stun(p, cx, cy, s):
    p.ellipse(cx, cy + 4 * s, 30 * s, 10 * s, "none", "gold", 3.5)
    for a in (-90, 30, 150):
        x, y = polar(cx, cy + 4 * s, 30 * s, a)
        p.poly(star(x, y * 0.34 + (cy + 4 * s) * 0.66, 10 * s, 4.5 * s, 5), "gold", "ink", 1.8)
    sparkle(p, cx + 16 * s, cy - 18 * s, 8 * s)


@emblem
def _e_root(p, cx, cy, s):
    for x, dx in ((-14, -12), (0, 0), (14, 12)):
        p.stroke(f"M{f(cx + x * s)} {f(cy - 26 * s)} Q{f(cx + (x + dx * 0.3) * s)} {f(cy)} {f(cx + (x + dx) * s)} {f(cy + 24 * s)}",
                 "wood", 6 * s)
    for y in (-10, 6):
        p.stroke(f"M{f(cx - 24 * s)} {f(cy + y * s)} Q{f(cx)} {f(cy + (y + 10) * s)} {f(cx + 24 * s)} {f(cy + y * s)}",
                 "silk_line", 2.4 * s)


@emblem
def _e_poison(p, cx, cy, s):
    droplet(p, cx, cy, 1.6 * s, "poison")
    _skull(p, cx, cy + 10 * s, 0.55 * s, "white")


@emblem
def _e_burn(p, cx, cy, s):
    flame(p, cx, cy + 4 * s, 1.2 * s)


@emblem
def _e_grounded(p, cx, cy, s):
    _wing(p, cx - 8 * s, cy - 6 * s, 0.9 * s)
    arrow(p, cx + 20 * s, cy - 24 * s, cx + 20 * s, cy + 24 * s, "red", 7 * s, 14 * s)


@emblem
def _e_reveal(p, cx, cy, s):
    rays(p, cx, cy, 22 * s, 34 * s, 12, "~glow", 3, opacity=0.8)
    _eye(p, cx, cy, s * 0.85, True, "blue")


@emblem
def _e_stealth(p, cx, cy, s):
    p.circle(cx, cy, 30 * s, "shadow", "ink", 2.5, opacity=0.8)
    _eye(p, cx, cy, s * 0.7, False)


@emblem
def _e_burrowed(p, cx, cy, s):
    hole(p, cx, cy + 10 * s, 28 * s, 11 * s)
    for x in (-8, -3, 3, 8):
        p.circle(cx + x * s, cy + 11 * s, 1.8 * s, "~eye", None, 0)
    arrow(p, cx, cy - 30 * s, cx, cy - 2 * s, "gold", 6 * s, 12 * s)


@emblem
def _e_jelly(p, cx, cy, s):
    droplet(p, cx, cy + 4 * s, 1.5 * s, "heal")
    for a in (-40, 40, 140, 220):
        x, y = polar(cx, cy, 34 * s, a)
        plus(p, x, y, 0.3 * s, "heal")


@glyph
def aura(p, emblem="eye"):
    """Aura ability: glowing concentric rings around an emblem."""
    for r, o in ((50, 0.25), (42, 0.4), (34, 0.55)):
        p.circle(64, 64, r, "none", "~glow", 2.5, opacity=o)
    EMBLEMS["e_" + emblem](p, 64, 64, 1.0)


@glyph
def buff(p, emblem="stun"):
    """Buff/debuff mark: one emblem on the good or bad background."""
    EMBLEMS["e_" + emblem](p, 64, 66, 1.15)


# --- abilities ---

@glyph
def charge(p, horn=False):
    """Charge: a head-down rush with trailing chevrons."""
    for i, x in enumerate((26, 42)):
        p.poly([(x - 10, 34), (x + 4, 64), (x - 10, 94), (x - 2, 94), (x + 12, 64), (x - 2, 34)], "~white", None, 0,
               opacity=0.35 + i * 0.25)
    if horn:
        p.path("M58 104 C56 74 62 46 84 22 C90 16 100 20 98 28 C92 30 86 36 82 46 C74 66 74 86 76 104 Z",
               "beetle_horn", "ink", 3)
        p.blob(sym([(70, 84), (96, 86), (108, 100), (70, 116)], 70), "beetle_horn", "ink", 2.5)
    else:
        # Side view of a soldier's head, mandibles open, rushing right.
        p.stroke("M62 48 Q66 28 82 22 Q90 20 94 28", "leg", 3.2)
        p.path("M78 56 Q104 44 112 62 Q98 56 80 64 Z", "mandible", "ink", 2.5)
        p.path("M78 72 Q104 86 112 66 Q98 74 80 66 Z", "mandible", "ink", 2.5)
        p.blob([(40, 52), (60, 44), (78, 52), (82, 66), (72, 80), (50, 82), (38, 70)], "body", "ink", 3)
        p.ellipse(66, 58, 6, 8, "eye", "ink", 1.8)
        p.shine(64, 55, 2, 2.6, opacity=0.9)
        p.shine(50, 54, 8, 4, rot=-20, opacity=0.4)
    for a in (-30, 0, 30):
        x, y = polar(110, 64, 12, a)
        p.line(110, 64, x, y, "~glow", 3, outline=False, opacity=0.8)


@glyph
def shield_wall(p):
    """Toggle: three chitin shields locked edge to edge."""
    for x, y, fill in ((36, 70, "dark_plate"), (92, 70, "dark_plate"), (64, 62, "steel")):
        shield(p, x, y, 40, 54, fill, "gold")


@glyph
def acid_arc(p):
    """A lobbed glob of acid: dotted arc and a splash on landing."""
    for i in range(7):
        t = i / 7
        x = 22 + t * 70
        y = 96 - 4 * 62 * t * (1 - t)
        p.circle(x, y, 2 + t * 2.4, "~acid_glow", None, 0, opacity=0.4 + t * 0.5)
    droplet(p, 86, 40, 1.0, "acid")
    for a in (-160, -120, -60, -20):
        x, y = polar(96, 98, 14, a)
        p.ellipse(x, y, 4, 3, "acid", "ink", 1.4)
    p.ellipse(96, 102, 22, 7, "acid", "ink", 2.2)


@glyph
def stinger_burst(p):
    """Stingers sprayed in every direction around a striped abdomen."""
    for a in range(0, 360, 30):
        x0, y0 = polar(64, 64, 26, a)
        x1, y1 = polar(64, 64, 48, a)
        arrow(p, x0, y0, x1, y1, "steel", 3.5, 9)
    p.circle(64, 64, 20, "body", "ink", 3)
    for dy in (-8, 4):
        p.path(f"M46 {64 + dy} Q64 {58 + dy} 82 {64 + dy} L82 {70 + dy} Q64 {64 + dy} 46 {70 + dy} Z", "dark", None, 0)
    p.circle(64, 64, 20, "none", "ink", 3)


@glyph
def cocoon(p):
    """An enemy wrapped tight in silk, life draining out."""
    for side in (False, True):
        ctx = mirrored(p) if side else None
        if ctx:
            ctx.__enter__()
        p.stroke("M82 46 L100 34 L108 44", "leg", 3.4)
        p.stroke("M84 84 L102 92 L104 106", "leg", 3.4)
        if ctx:
            ctx.__exit__(None, None, None)
    p.ellipse(64, 64, 22, 38, "silk", "ink", 3)
    for k in range(-3, 4):
        y = 64 + k * 9
        p.stroke(f"M43 {y + 4} Q64 {y - 6} 85 {y + 2}", "~#7aa8a4", 1.6, outline=False)
    p.shine(56, 46, 4, 8, opacity=0.7)
    for x, y in ((96, 64), (104, 76), (88, 104)):
        droplet(p, x, y, 0.3, "heart", shine=False)


@glyph
def egg_sac(p, brood="spiderling"):
    """A silk egg sac; its mark tells what hatches."""
    p.line(64, 14, 64, 30, "silk_line", 2, outline=False)
    p.ellipse(64, 70, 34, 40, "silk", "ink", 3)
    for k in (-0.6, -0.2, 0.2, 0.6):
        p.stroke(f"M{f(64 - 34 * (1 - k * k) ** 0.5)} {f(70 + 40 * k)} Q64 {f(70 + 40 * k + 8)} "
                 f"{f(64 + 34 * (1 - k * k) ** 0.5)} {f(70 + 40 * k)}", "~#7aa8a4", 1.4, outline=False)
    for x, y in ((52, 56), (72, 52), (60, 76), (78, 72), (48, 84)):
        p.circle(x, y, 5, "~egg", None, 0, opacity=0.75)
    p.shine(50, 46, 6, 9, rot=-20, opacity=0.6)
    if brood == "trapdoor":
        p.path("M40 106 Q64 92 88 106 L94 114 L34 114 Z", "earth_dark", "ink", 2.5)
        p.path("M44 100 Q40 84 60 80", "none", "earth", 3)
    elif brood == "widow":
        p.poly([(54, 58), (74, 58), (64, 72)], "red", "ink", 1.8)
        p.poly([(64, 72), (74, 86), (54, 86)], "red", "ink", 1.8)


@glyph
def egg_clutch(p, brood="broodling"):
    """Ant eggs; the clutch's mark tells what hatches."""
    if brood == "elite":
        rays(p, 64, 64, 22, 54, 12, "~glow", 3.5, opacity=0.5)
        egg(p, 64, 70, 24, 32, "gold")
        crown(p, 64, 40, 26, 14, gems=True)
        return
    if brood == "broodling":
        for x, y, r in ((44, 82, 13), (84, 82, 13), (64, 90, 14), (54, 58, 12), (76, 58, 12), (64, 36, 11)):
            egg(p, x, y, r * 0.8, r)
        return
    egg(p, 50, 86, 12, 15)
    egg(p, 80, 88, 11, 14)
    egg(p, 64, 56, 22, 28)
    if brood == "soldier":
        sword(p, 64, 78, 40, -90, 0.8)
    elif brood == "spitter":
        droplet(p, 64, 60, 0.75, "acid")


@glyph
def great_web(p):
    """Ultimate: a great web across the field, prey stuck in it."""
    web(p, 64, 64, 56, spokes=14, rings=6, color="silk_line", width=2.0, rot=-8)
    for x, y in ((40, 46), (84, 80), (52, 92)):
        p.ellipse(x, y, 6, 9, "silk", "ink", 1.8, rot=30)
    p.circle(64, 64, 6, "accent", "ink", 1.8)


@glyph
def silk_venom(p):
    """Passive: a silk strand that drips violet venom."""
    p.stroke("M20 28 Q60 20 66 52 Q70 80 104 90", "silk_line", 4.5)
    p.stroke("M22 40 Q50 36 56 60", "~silk_line", 2, outline=False, opacity=0.7)
    droplet(p, 66, 82, 1.0, "poison")
    droplet(p, 92, 104, 0.5, "poison")


@glyph
def venom_fang(p):
    """A huge venom-wet fang."""
    _fang(p, 60, 58, 1.6, "steel")
    droplet(p, 52, 104, 0.6, "poison")
    p.path("M48 30 Q60 50 56 80", "none", "~poison", 3, opacity=0.6)


@glyph
def web_snare(p):
    """A web net in flight, its lines snapping shut."""
    speed_lines(p, 40, 64, 3, 24, 12)
    p.circle(76, 64, 30, "none", "silk_line", 2.5)
    web(p, 76, 64, 30, spokes=8, rings=3, color="silk_line", width=2.0)
    for a in (-60, 0, 60):
        x, y = polar(76, 64, 30, a)
        p.circle(x, y, 3.4, "silk", "ink", 1.4)


@glyph
def roar(p):
    """Empress Roar: a crowned head with shockwave rings."""
    waves(p, 64, 66, 28, 3, 10, -40, 40, "~glow", 4.5)
    waves(p, 64, 66, 28, 3, 10, 140, 220, "~glow", 4.5)
    with place(p, 64, 70, 0.5):
        p.blob(sym([(64, 30), (80, 32), (92, 42), (96, 56), (92, 72), (82, 84), (70, 92), (64, 93)]), "body_flat",
               "ink", 4)
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.path("M70 88 Q100 96 84 124 Q80 106 62 98 Z", "dark_plate", "ink", 4)
            p.ellipse(84, 55, 7.5, 10, "~accent", "ink", 3, rot=-15)
            if ctx:
                ctx.__exit__(None, None, None)
    crown(p, 64, 52, 30, 16, gems=True)


@glyph
def spray(p):
    """Formic Spray: a cone of acid fanning out over an area."""
    p.path("M20 70 L106 30 Q118 64 106 98 Z", "~acid_glow", None, 0, opacity=0.35)
    p.ellipse(22, 70, 10, 14, "body_flat", "ink", 2.5)
    for x, y, s in ((50, 62, 0.45), (66, 50, 0.5), (72, 76, 0.55), (90, 44, 0.45), (94, 68, 0.6), (88, 92, 0.5)):
        droplet(p, x, y, s, "acid", shine=False)


@glyph
def heal_spit(p, strength="small"):
    """Healing spit: a stream of fluid arcing onto a glowing plus."""
    strong = strength == "strong"
    for i in range(6):
        t = i / 6
        x = 24 + t * 52
        y = 34 + 60 * t * t
        p.circle(x, y, 2.4 + t * 2, "~heal", None, 0, opacity=0.5 + t * 0.4)
    droplet(p, 30, 38, 0.8 if strong else 0.55, "heal")
    rays(p, 86, 86, 18, 34 if strong else 26, 10, "~glow", 3, opacity=0.6)
    plus(p, 86, 86, 0.95 if strong else 0.65, "heart" if strong else "heal")


@glyph
def cocoon_zone(p):
    """Regen Cocoon: a silk cocoon on a glowing circle that heals all inside."""
    p.ellipse(64, 94, 50, 15, "~heal", None, 0, opacity=0.4)
    p.ellipse(64, 94, 50, 15, "none", "~glow", 2.5, opacity=0.8)
    p.ellipse(64, 66, 18, 30, "silk", "ink", 3)
    for k in range(-2, 3):
        y = 66 + k * 10
        p.stroke(f"M47 {y + 3} Q64 {y - 5} 81 {y + 1}", "~#7aa8a4", 1.6, outline=False)
    for x, y in ((26, 74), (100, 70), (40, 50), (90, 44)):
        plus(p, x, y, 0.3, "heal")


@glyph
def silk_patch(p):
    """Silk Patch: a silk dressing stuck over a wound, healing slowly."""
    with p.group("rotate(-30 64 64)"):
        p.rect(22, 48, 84, 32, "silk", "ink", 3, rx=14)
        p.rect(48, 52, 32, 24, "heal", "ink", 2, rx=4)
        for x in (32, 38, 90, 96):
            for y in (58, 70):
                p.circle(x, y, 1.6, "~#7aa8a4", None, 0)
    plus(p, 64, 64, 0.4, "white")
    sparkle(p, 98, 30, 8)


@glyph
def silk_wrap(p):
    """Silk Wrap: a shell bound in healing silk (heal, regen, armor)."""
    shield(p, 64, 64, 54, 66, "dark_plate", "gold", boss=False)
    for k in (-18, -4, 10, 24):
        p.stroke(f"M30 {64 + k + 8} Q64 {64 + k - 8} 98 {64 + k + 2}", "silk_line", 3)
    heart(p, 64, 60, 0.7)
    plus(p, 96, 30, 0.45, "heal")


@glyph
def royal_jelly(p):
    """Heal: a golden drop of royal jelly with a healing plus."""
    rays(p, 64, 62, 30, 50, 12, "~glow", 3, opacity=0.5)
    droplet(p, 60, 66, 2.0, "heal")
    plus(p, 92, 34, 0.7, "heart")


@glyph
def swarm_call(p):
    """Ultimate: the whole colony spiralling in to the Queen's call."""
    for i in range(18):
        r = 14 + i * 2.4
        a = i * 40
        x, y = polar(64, 64, r, a)
        _ant_mini(p, x, y, a + 100, 0.45 + i * 0.015)
    crown(p, 64, 70, 22, 12, gems=True)


@glyph
def wing_buffet(p):
    """Passive: wingbeats that knock the target back and slow it."""
    _wing(p, 48, 64, 1.5)
    waves(p, 72, 64, 22, 3, 10, -40, 40, "~white", 4)


@glyph
def burning_venom(p):
    """Passive: acid that sets the target alight."""
    flame(p, 64, 66, 1.35)
    droplet(p, 82, 92, 0.55, "acid")


@glyph
def dig(p, way="down", who="order"):
    """Burrow / unburrow: an arrow into (or out of) a hole."""
    hole(p, 64, 92, 34, 12)
    if who == "spider":
        for side in (False, True):
            ctx = mirrored(p) if side else None
            if ctx:
                ctx.__enter__()
            p.stroke("M74 88 Q86 60 100 62 L106 76", "leg", 4)
            if ctx:
                ctx.__exit__(None, None, None)
    if way == "down":
        arrow(p, 64, 22, 64, 86, "gold", 12, 22)
    else:
        arrow(p, 64, 88, 64, 22, "green", 12, 22)


@glyph
def neurotoxin(p):
    """Passive: venom that scrambles the nerves."""
    droplet(p, 60, 66, 2.1, "poison")
    _bolt(p, 62, 74, 1.0, "gold")


@glyph
def stomp(p):
    """Stomp: a huge hairy leg slams down, the ground cracks and shakes."""
    p.ellipse(64, 98, 52, 13, "none", "~glow", 3, opacity=0.6)
    p.ellipse(64, 98, 38, 9, "earth", "ink", 2.5)
    for x1, y1 in ((30, 104), (98, 108), (58, 112), (84, 92), (40, 92)):
        p.line(64, 98, x1, y1, "earth_dark", 2.2, outline=False)
    for x, y, d in ((92, 6, (78, 46)), ):
        p.stroke(f"M{x} {y} L{d[0]} {d[1]}", "leg", 14)
        p.stroke(f"M{d[0]} {d[1]} L66 90", "leg", 11)
    for t in (0.2, 0.45, 0.7):
        x, y = 92 + (78 - 92) * t, 6 + 40 * t
        p.line(x, y, x + 9, y - 2, "leg", 2, outline=True)
        x, y = 78 + (66 - 78) * t, 46 + 44 * t
        p.line(x, y, x + 8, y + 1, "leg", 2, outline=True)
    p.circle(78, 46, 7, "accent", "ink", 2)
    p.poly([(60, 88), (72, 88), (64, 100)], "dark_plate", "ink", 2)
    for a in (200, 235, 305, 340):
        x, y = polar(64, 94, 30, a)
        p.poly(star(x, y, 7, 2.5, 4), "~glow", None, 0)


@glyph
def web_shot(p):
    """Passive: a sticky silk shot that slows."""
    speed_lines(p, 54, 64, 3, 30, 12)
    p.circle(80, 64, 18, "silk", "ink", 2.5)
    web(p, 80, 64, 18, spokes=6, rings=2, color="~#7aa8a4", width=1.2)
    for a in (30, 90, 150, 210, 270, 330):
        x, y = polar(80, 64, 26, a)
        p.line(*polar(80, 64, 18, a), x, y, "silk_line", 2, outline=False)


# --- orders ---

@glyph
def order(p, what="move"):
    """Unit orders (command card row 0/1)."""
    if what == "move":
        _boot(p, 52, 70, 1.15, "wood")
        arrow(p, 66, 92, 106, 30, "gold", 8, 16)
    elif what == "stop":
        p.blob([(40, 112), (36, 60), (40, 36), (48, 36), (52, 60), (52, 28), (60, 26), (64, 58), (66, 22), (74, 22),
                (76, 58), (80, 30), (88, 30), (88, 66), (98, 54), (106, 58), (92, 92), (80, 112)], "red_hand", "ink",
               3, tension=0.4)
    elif what == "hold":
        shield(p, 64, 62, 60, 74, "steel", "gold")
        p.rect(54, 52, 20, 22, "~#000000", None, 0, opacity=0.25)
    elif what == "attack":
        sword(p, 34, 94, 76, -45, 1.0)
        sword(p, 94, 94, 76, -135, 1.0)
    elif what == "patrol":
        curved_arrow(p, 64, 64, 34, 200, 340, "gold", 9, 16)
        curved_arrow(p, 64, 64, 34, 20, 160, "steel", 9, 16)
    elif what == "gather":
        p.path("M30 70 L98 70 L88 108 L40 108 Z", "wood", "ink", 3)
        for y in (80, 92):
            p.line(34, y, 94, y, "~earth_dark", 1.8, outline=False)
        p.path("M36 72 Q64 20 92 72", "none", "wood", 4)
        crystal(p, 54, 58, 0.7)
        p.circle(76, 62, 9, "berry", "ink", 2)
    elif what == "build":
        # A hammer whose head is a pair of mandibles.
        p.rect(58, 40, 10, 72, "wood", "ink", 2.5, rx=3)
        p.rect(30, 26, 66, 20, "steel", "ink", 3, rx=4)
        p.path("M96 28 Q114 30 110 48 Q104 40 96 42 Z", "dark_plate", "ink", 2.2)
        p.path("M30 28 Q14 34 18 50 Q24 40 30 42 Z", "dark_plate", "ink", 2.2)
        p.rect(36, 30, 54, 4, "~#ffffff", None, 0, opacity=0.4)
    elif what == "mutate":
        helix(p, 64, 18, 110, amp=22, turns=1.5, a="accent", b="green")
    elif what == "rally":
        p.rect(36, 18, 7, 94, "wood", "ink", 2.5, rx=2)
        p.path("M43 22 Q64 14 80 24 Q92 30 104 24 L104 62 Q92 68 80 62 Q64 52 43 60 Z", "cloth", "ink", 2.5)
        p.ellipse(40, 112, 18, 5, "earth_dark", "ink", 2)
        p.circle(39, 16, 5, "gold", "ink", 2)
    elif what == "spellbook":
        p.path("M20 34 Q42 26 64 36 Q86 26 108 34 L108 100 Q86 92 64 102 Q42 92 20 100 Z", "parchment", "ink", 3)
        p.line(64, 36, 64, 102, "ink", 2, outline=False)
        p.path("M16 38 L16 106 Q40 96 64 108 Q88 96 112 106 L112 38", "none", "cloth", 4)
        for y in (48, 58, 68, 78):
            p.line(28, y, 56, y - 2, "~earth_dark", 1.6, outline=False, opacity=0.7)
        p.poly(star(86, 64, 14, 6, 5), "accent", "ink", 2)
    elif what == "learn":
        rays(p, 64, 64, 30, 52, 12, "~glow", 3.5, opacity=0.6)
        plus(p, 64, 64, 1.6, "gold")
    elif what == "back":
        curved_arrow(p, 64, 70, 32, -20, -200, "gold", 10, 18)
    elif what == "cancel":
        p.poly([(30, 40), (40, 30), (64, 54), (88, 30), (98, 40), (74, 64), (98, 88), (88, 98), (64, 74), (40, 98),
                (30, 88), (54, 64)], "red", "ink", 3)
    else:
        raise ValueError(what)


# --- resources ---

@glyph
def resource(p, what="food"):
    if what == "food":
        for x, y, r in ((48, 74, 16), (78, 72, 17), (62, 94, 16), (62, 56, 14)):
            p.circle(x, y, r, "berry", "ink", 2.5)
            p.shine(x - r * 0.35, y - r * 0.35, r * 0.25, r * 0.18, rot=-30, opacity=0.8)
        p.path("M62 44 Q66 26 84 22 Q80 38 62 44 Z", "leaf", "ink", 2.2)
        p.stroke("M62 44 Q60 34 54 28", "wood", 2.5)
    elif what == "minerals":
        crystal(p, 44, 74, 1.0)
        crystal(p, 84, 76, 0.9)
        crystal(p, 64, 60, 1.6)
        p.ellipse(64, 104, 40, 7, "stone", "ink", 2)
    elif what == "supply":
        # Population: three ant heads, one leg-and-mouth each.
        for x, y, sc in ((38, 62, 0.42), (90, 62, 0.42), (64, 76, 0.58)):
            with place(p, x, y, sc):
                for side in (False, True):
                    ctx = mirrored(p) if side else None
                    if ctx:
                        ctx.__enter__()
                    p.stroke("M72 34 Q82 14 102 18", "leg", 5)
                    if ctx:
                        ctx.__exit__(None, None, None)
                p.blob(sym([(64, 28), (82, 30), (96, 46), (96, 64), (84, 82), (64, 90)]), "body", "ink", 5)
                for side in (-1, 1):
                    p.ellipse(64 + side * 19, 54, 8, 11, "eye", "ink", 3)
                p.shine(52, 40, 12, 6, rot=-18, opacity=0.4)
    elif what == "time":
        p.rect(36, 20, 56, 8, "wood", "ink", 2.5, rx=2)
        p.rect(36, 100, 56, 8, "wood", "ink", 2.5, rx=2)
        p.path("M42 28 L86 28 Q86 52 66 64 Q86 76 86 100 L42 100 Q42 76 62 64 Q42 52 42 28 Z", "glass", "ink", 2.5)
        p.path("M50 36 L78 36 Q76 50 64 58 Q52 50 50 36 Z", "sand", None, 0)
        p.path("M48 98 Q52 82 64 78 Q76 82 80 98 Z", "sand", None, 0)
    else:
        raise ValueError(what)


# --- UI ---

@glyph
def ui_mark(p, what="lock"):
    if what == "lock":
        p.stroke("M46 62 V46 a18 18 0 0 1 36 0 V62", "steel", 8)
        p.rect(32, 58, 64, 50, "gold", "ink", 3, rx=8)
        p.circle(64, 78, 7, "black", None, 0)
        p.poly([(60, 82), (68, 82), (67, 98), (61, 98)], "black", None, 0)
    elif what == "learn":
        plus(p, 64, 64, 2.0, "green")
    elif what == "skill_point":
        rays(p, 64, 64, 30, 50, 10, "~glow", 3, opacity=0.6)
        p.poly(star(64, 64, 34, 14, 5), "gold", "ink", 3)
        p.poly(star(64, 64, 18, 8, 5), "~#ffffff", None, 0, opacity=0.35)
    elif what == "autocast":
        curved_arrow(p, 64, 64, 34, -60, 120, "gold", 7, 14)
        curved_arrow(p, 64, 64, 34, 120, 300, "gold", 7, 14)
        sparkle(p, 64, 64, 14)
    elif what == "empty":
        p.rect(26, 26, 76, 76, "none", "~#000000", 3, rx=6, opacity=0.5)
    elif what == "unknown":
        p.path("M44 46 Q44 22 64 22 Q86 22 86 44 Q86 58 72 64 Q66 68 66 80 L56 80 Q56 62 66 56 Q74 52 74 44 "
               "Q74 34 64 34 Q56 34 56 46 Z", "parchment", "ink", 3)
        p.circle(61, 96, 7, "parchment", "ink", 3)
    else:
        raise ValueError(what)


@glyph
def mutation(p, to="", glyph_params="", from_unit="", species=""):
    """Mutation: the unit it becomes, with a DNA badge. `to` names the
    target unit's glyph; glyph_params is its params as a sorted repr;
    from_unit and species keep two routes to the same unit apart (the
    species palette and accent show the difference)."""
    import ast
    params = dict(ast.literal_eval(glyph_params)) if glyph_params else {}
    with place(p, 70, 58, 0.84):
        GLYPHS[to](p, **params)
    p.circle(30, 98, 17, "mutation_badge", "ink", 2.5)
    helix(p, 30, 86, 110, amp=8, turns=1.0, a="accent", b="green", rungs=False)
