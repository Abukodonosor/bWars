"""Look of the set: category backgrounds, ability schools, faction accents,
creature palettes, the bevelled chitin-and-gold frame, and the button state
variants (hover, pressed, disabled, locked)."""

from __future__ import annotations

import catalog_parasites
import catalog_races
import catalog_termites

from svg import Doc, darken, f, hexc, lighten, luma, mix, recolor, rgb, star

SIZE = 128

# Background radial gradient per category: (centre, mid, edge).
BACKGROUNDS = {
    "units": ("#7d93ad", "#3d4d63", "#141b26"),
    "buildings": ("#c08a48", "#6e4520", "#1f1208"),
    "heroes": ("#d29a4a", "#6a3a1a", "#1a0c06"),
    "orders": ("#6f7b86", "#353f49", "#0f1317"),
    "mutations": ("#5fb39a", "#24584c", "#08191a"),
    "resources": ("#8a7656", "#43361f", "#140f08"),
    "buffs_good": ("#6fb04a", "#2c5a1c", "#0b1a07"),
    "buffs_bad": ("#c0503a", "#5e1a12", "#1c0604"),
    "ui": ("#7a6a52", "#3a3022", "#110d08"),
}

# Ability schools (WC3 style: the background tells the school at a glance).
SCHOOLS = {
    "acid": ("#a6e83a", "#3f7a12", "#0d2005"),
    "poison": ("#b36ae6", "#55248a", "#160626"),
    "fire": ("#ffb040", "#c4440e", "#2a0802"),
    "silk": ("#eafffb", "#6fb8b0", "#123232"),
    "heal": ("#f0e070", "#7fa82a", "#1a2a06"),
    "physical": ("#c4ccd8", "#5a6474", "#14181e"),
    "earth": ("#c49a5a", "#6a4a22", "#1c1208"),
    "shadow": ("#7a7af0", "#2e2e8a", "#08081e"),
}

# Faction accent: a thin ring inside the gold bevel and the creature's markings.
FACTIONS = {
    "ants": "#e08a2e",      # colony amber (shared by both species)
    "red_ants": "#e8462a",  # ember red
    "yellow_ants": "#f2d22a",  # sulphur yellow
    "spiders": "#a45cf0",   # violet
    "termites": catalog_termites.FACTION,  # ivory clay
    "neutral": "#8fae7a",
    "any": "#8fae7a",  # shared-pool heroes keep the neutral accent
    "none": "#d8b060",
}

INK = "#0b0705"

# Creature palettes. Tuples are vertical gradients (top, bottom).
CREATURES = {
    "ant": {"mandible": ("#d8945a", "#4a200c"), "body": ("#9a5a34", "#2c140a"), "dark": ("#4a2614", "#120804"), "light": "#e8a870",
            "eye": ("#3a3f4a", "#050608"), "leg": "#5a2e18"},
    "red_ant": {"mandible": ("#ff9a6a", "#6a1406"), "body": ("#e0533a", "#4a0e06"), "dark": ("#7a1c10", "#1e0402"), "light": "#ffb08a",
                "eye": ("#3a2a2a", "#050202"), "leg": "#8a2414"},
    "yellow_ant": {"mandible": ("#fff4a0", "#8a6408"), "body": ("#f0c84a", "#6a4a08"), "dark": ("#8a6410", "#2a1a02"), "light": "#fff0a0",
                   "eye": ("#3a3020", "#060402"), "leg": "#a07818"},
    "spider": {"body": ("#6a4a8a", "#140a20"), "dark": ("#2e1a42", "#06020c"), "light": "#c8a0f0",
               "eye": ("#ff6a5a", "#5a0808"), "leg": "#3a2452"},
    "widow": {"body": ("#3a3448", "#050408"), "dark": ("#1a1622", "#020104"), "light": "#9a90b8",
              "eye": ("#ff5040", "#500606"), "leg": "#1e1a28"},
    "tarantula": {"body": ("#8a5a32", "#22120a"), "dark": ("#4a2c14", "#120804"), "light": "#f0b070",
                  "eye": ("#ffcf5a", "#6a3a04"), "leg": "#5a3618"},
    "weaver": {"body": ("#d8f0ec", "#5a8a88"), "dark": ("#7aa8a4", "#203a3a"), "light": "#ffffff",
               "eye": ("#a45cf0", "#2a0a4a"), "leg": "#8ab8b4"},
    "beetle": {"body": ("#5a7a8a", "#0e1a22"), "dark": ("#2a3e4a", "#060c10"), "light": "#b8e0f0",
               "eye": ("#e8a33a", "#4a2a04"), "leg": "#2a3a44"},
    "bee": {"body": ("#ffd24a", "#a06a08"), "dark": ("#2a1a08", "#050302"), "light": "#fff6c0",
            "eye": ("#3a3020", "#050302"), "leg": "#2a1a08"},
}
CREATURES.update(catalog_termites.CREATURES)
CREATURES.update(catalog_races.CREATURES)
FACTIONS.update(catalog_races.FACTIONS)
CREATURES.update(catalog_parasites.CREATURES)
FACTIONS.update(catalog_parasites.FACTIONS)

# Shared materials for props, buildings and symbols.
MATERIALS = {
    "gold": ("#fff2a8", "#a8701a"), "gold_dark": "#6a4208", "steel": ("#f4f8ff", "#5a6676"),
    "steel_dark": "#2a323e", "wood": ("#b07a42", "#4a2a10"), "earth": ("#a87a4a", "#3a240e"),
    "earth_dark": ("#5a3a1c", "#1a0e04"), "stone": ("#b4aca0", "#4a4438"), "hole": ("#1a100a", "#000000"),
    "acid": ("#e8ff7a", "#4a9a0a"), "acid_glow": "#c8ff40", "poison": ("#e0a0ff", "#5a1a9a"),
    "fire": ("#fff27a", "#e8400a"), "fire_core": "#fff8d0", "silk": ("#ffffff", "#a8d8d4"),
    "silk_line": "#eafffb", "heal": ("#fff7a0", "#6ab82a"), "heart": ("#ff8a8a", "#a8101a"),
    "leaf": ("#a8e85a", "#2a6a10"), "berry": ("#ff6a8a", "#7a0a2a"), "crystal": ("#d8f4ff", "#2a7ad8"),
    "crystal_dark": "#164a8a", "egg": ("#fffbe8", "#c8b88a"), "egg_dark": "#8a7a50", "shadow": ("#9a9aff", "#1a1a5a"),
    "web": "#f4fffc", "wing": ("#ffffff", "#9ad0e8"), "red": ("#ff5a4a", "#8a0a06"), "green": ("#9af06a", "#2a7a1a"),
    "blue": ("#8ac8ff", "#1a4a9a"), "violet": ("#d8a0ff", "#4a1a8a"), "white": "#ffffff", "black": "#000000",
    "cloth": ("#e04a3a", "#6a0a0a"), "parchment": ("#fff0c8", "#b89058"), "fungus": ("#f8e0c8", "#a8705a"),
    "mushroom": ("#e86a4a", "#7a1a0a"), "glow": "#fff6c8", "dark_plate": ("#6a4632", "#140804"),
    "beetle_horn": ("#5a7e90", "#0a141a"), "jelly": ("#fff6b0", "#d8901a"), "body_flat": ("#9a5a34", "#2c140a"), "glass": ("#e8f8ff", "#7aa8c8"),
    "sand": ("#ffe08a", "#c8902a"), "mutation_badge": ("#3a8a7a", "#0a2a24"), "red_hand": ("#ff6a5a", "#9a100a"),
}


def palette(creature: str | None, accent: str) -> dict:
    pal = {"ink": INK, "accent": (lighten(accent, 0.35), darken(accent, 0.45)), "accent_flat": accent}
    pal.update(MATERIALS)
    pal.update(CREATURES["ant"])  # symbols borrow eyes and chitin from the ant palette
    if creature:
        pal.update(CREATURES[creature])
    return pal


def bg_colors(category: str, school: str | None, faction: str) -> tuple[str, str, str]:
    if category == "abilities":
        return SCHOOLS[school or "physical"]
    if category == "heroes":
        base = BACKGROUNDS["heroes"]
        acc = FACTIONS.get(faction, FACTIONS["none"])
        return (mix(base[0], acc, 0.35), mix(base[1], acc, 0.25), base[2])
    return BACKGROUNDS[category]


# --- frame ---

def frame_under(doc: Doc, out: list[str], category: str, bg: tuple, accent: str, hero: bool) -> str:
    """Outer chitin rim, gold bevel, groove, accent ring and the background.
    Returns the clip url for the glyph area."""
    small = category == "buffs"
    out.append(f'<rect x="0" y="0" width="128" height="128" rx="12" fill="{doc.linear([(0, "#4a3624"), (0.5, "#1c120a"), (1, "#060402")])}"/>')
    # Gold bevel: bright top-left, deep bottom-right. Heroes get a thicker, brighter ring.
    if hero:
        gold = [(0, "#fffbe0"), (0.25, "#ffd65a"), (0.55, "#c08218"), (0.8, "#6a3e06"), (1, "#ffe08a")]
        inset = 3.0
    elif small:
        gold = [(0, "#cfc0a0"), (0.5, "#6a5a40"), (1, "#2a2014")]
        inset = 3.5
    else:
        gold = [(0, "#f4dc96"), (0.35, "#b8893a"), (0.75, "#5a3c12"), (1, "#a8803a")]
        inset = 3.5
    out.append(f'<rect x="{f(inset)}" y="{f(inset)}" width="{f(128 - 2 * inset)}" height="{f(128 - 2 * inset)}" '
               f'rx="9" fill="{doc.linear(gold, 0, 0, 1, 1)}"/>')
    # Engraved line along the bevel.
    out.append(f'<rect x="6.5" y="6.5" width="115" height="115" rx="7" fill="none" stroke="#000000" '
               f'stroke-opacity="0.35" stroke-width="1"/>')
    g = 10.0 if hero else 9.0
    out.append(f'<rect x="{f(g)}" y="{f(g)}" width="{f(128 - 2 * g)}" height="{f(128 - 2 * g)}" rx="6" fill="#0a0604"/>')
    # Faction accent ring.
    a = g + 1.6
    out.append(f'<rect x="{f(a)}" y="{f(a)}" width="{f(128 - 2 * a)}" height="{f(128 - 2 * a)}" rx="5" fill="none" '
               f'stroke="{accent}" stroke-width="1.6" stroke-opacity="0.9"/>')
    b = a + 1.4
    w = 128 - 2 * b
    out.append(f'<rect x="{f(b)}" y="{f(b)}" width="{f(w)}" height="{f(w)}" rx="4" '
               f'fill="{doc.radial([(0, bg[0]), (0.55, bg[1]), (1, bg[2])], cx=0.5, cy=0.42, r=0.72)}"/>')
    # Chitin cell texture, very faint.
    cells = []
    for row in range(7):
        for col in range(7):
            cx = b + 8 + col * 16 + (8 if row % 2 else 0)
            cy = b + 6 + row * 14
            hx = [(cx + 7.5 * c, cy + 7.5 * s) for c, s in ((1, 0), (0.5, 0.87), (-0.5, 0.87), (-1, 0), (-0.5, -0.87), (0.5, -0.87))]
            cells.append("M" + " L".join(f"{f(x)} {f(y)}" for x, y in hx) + "Z")
    out.append(f'<path d="{"".join(cells)}" fill="none" stroke="{lighten(bg[0], 0.3)}" stroke-opacity="0.1" '
               f'stroke-width="1" clip-path="{doc.clip_rect(b, b, w, w, 4)}"/>')
    return doc.clip_rect(b, b, w, w, 4)


def frame_over(doc: Doc, out: list[str], category: str, hero: bool) -> None:
    g = 10.0 if hero else 9.0
    b = g + 3.0
    w = 128 - 2 * b
    # Vignette and top gloss.
    out.append(f'<rect x="{f(b)}" y="{f(b)}" width="{f(w)}" height="{f(w)}" rx="4" '
               f'fill="{doc.radial([(0, "#000000", 0), (0.62, "#000000", 0), (1, "#000000", 0.62)], r=0.75)}"/>')
    out.append(f'<path d="M{f(b)} {f(b + 4)} Q{f(b)} {f(b)} {f(b + 4)} {f(b)} L{f(128 - b - 4)} {f(b)} '
               f'Q{f(128 - b)} {f(b)} {f(128 - b)} {f(b + 4)} L{f(128 - b)} {f(b + 22)} Q64 {f(b + 34)} {f(b)} {f(b + 22)} Z" '
               f'fill="{doc.linear([(0, "#ffffff", 0.22), (1, "#ffffff", 0)])}"/>')
    # Inner bevel lip: light top-left, dark bottom-right.
    out.append(f'<rect x="{f(b + 0.75)}" y="{f(b + 0.75)}" width="{f(w - 1.5)}" height="{f(w - 1.5)}" rx="4" fill="none" '
               f'stroke="{doc.linear([(0, "#ffffff", 0.35), (0.5, "#ffffff", 0), (1, "#000000", 0.6)], 0, 0, 1, 1)}" stroke-width="1.5"/>')
    if category == "buffs":
        return
    # Corner studs.
    stud = doc.radial([(0, "#fff8d0"), (0.5, "#d8a640"), (1, "#4a2c06")], cx=0.35, cy=0.3, r=0.7)
    for x, y in ((6.5, 6.5), (121.5, 6.5), (6.5, 121.5), (121.5, 121.5)):
        out.append(f'<circle cx="{f(x)}" cy="{f(y)}" r="{3.6 if hero else 3}" fill="{stud}" stroke="#1a0e04" stroke-width="1"/>')
    if hero:
        _crown_glint(doc, out)


def _crown_glint(doc: Doc, out: list[str]) -> None:
    """Small gold crown riding the top bevel, with a star glint."""
    crown = [(50, 13), (50, 4), (55.5, 8.5), (60, 1.5), (64, 7), (68, 1.5), (72.5, 8.5), (78, 4), (78, 13)]
    out.append(f'<polygon points="{" ".join(f"{f(x)},{f(y)}" for x, y in crown)}" '
               f'fill="{doc.linear([(0, "#fffbe0"), (0.5, "#ffc840"), (1, "#8a5208")])}" stroke="#2a1604" '
               f'stroke-width="1.2" stroke-linejoin="round"/>')
    for x, c in ((57, "#e8302a"), (64, "#3a8aff"), (71, "#e8302a")):
        out.append(f'<circle cx="{x}" cy="10" r="1.7" fill="{c}" stroke="#2a1604" stroke-width="0.6"/>')
    sp = star(97, 15, 9, 1.6, 4)
    out.append(f'<polygon points="{" ".join(f"{f(x)},{f(y)}" for x, y in sp)}" fill="#ffffff" opacity="0.9"/>')
    out.append('<circle cx="97" cy="15" r="2.4" fill="#ffffff"/>')


# --- states ---

STATES = ("normal", "hover", "pressed", "disabled", "locked")


def _hover(c: str) -> str:
    r, g, b = rgb(c)
    return hexc(*(x + (1 - x) * 0.16 + 0.03 for x in (r, g, b)))


def _pressed(c: str) -> str:
    return darken(c, 0.3)


def _disabled(c: str) -> str:
    l = luma(c)
    grey = hexc(l, l, l)
    return darken(mix(grey, c, 0.1), 0.35)


def _locked(c: str) -> str:
    return darken(_disabled(c), 0.2)


def padlock(doc: Doc) -> str:
    """Padlock overlay for locked icons, kept in full colour."""
    body = doc.linear([(0, "#fff2b0"), (0.5, "#d0a040"), (1, "#5a3608")])
    shackle = doc.linear([(0, "#f0f4ff"), (1, "#6a7484")])
    # Bottom-right, at 60%, so the icon underneath stays recognisable.
    return ('<rect x="13" y="13" width="102" height="102" rx="4" fill="#000000" fill-opacity="0.2"/>'
            '<g transform="translate(86 84) scale(0.6) translate(-64 -78)">'
            '<circle cx="64" cy="76" r="40" fill="#000000" fill-opacity="0.45"/>'
            '<path d="M50 66 V52 a14 14 0 0 1 28 0 V66" fill="none" stroke="#0b0705" stroke-width="12" stroke-linecap="round"/>'
            f'<path d="M50 66 V52 a14 14 0 0 1 28 0 V66" fill="none" stroke="{shackle}" stroke-width="6" stroke-linecap="round"/>'
            f'<rect x="38" y="62" width="52" height="40" rx="7" fill="{body}" stroke="#0b0705" stroke-width="3"/>'
            '<rect x="42" y="65" width="44" height="6" rx="3" fill="#ffffff" fill-opacity="0.45"/>'
            '<circle cx="64" cy="79" r="6" fill="#1a0e04"/><path d="M61 82 L67 82 L66 94 L62 94 Z" fill="#1a0e04"/>'
            '</g>')


def apply_state(svg: str, state: str) -> str:
    if state == "normal":
        return svg
    if state == "hover":
        out = recolor(svg, _hover)
        # A gold hover glow on the bevel.
        return out.replace("</svg>", '<rect x="2" y="2" width="124" height="124" rx="11" fill="none" '
                           'stroke="#fff6c0" stroke-opacity="0.7" stroke-width="2.5"/></svg>')
    if state == "pressed":
        out = recolor(svg, _pressed)
        head, sep, tail = out.partition("</defs>")
        body = tail.replace("</svg>", "")
        return (head + sep + '<rect width="128" height="128" rx="12" fill="#000000"/>'
                '<g transform="translate(64 64) scale(0.94) translate(-64 -64)">' + body
                + '<rect x="9" y="9" width="110" height="110" rx="6" fill="none" stroke="#000000" '
                'stroke-opacity="0.55" stroke-width="5"/></g></svg>')
    if state == "disabled":
        return recolor(svg, _disabled)
    if state == "locked":
        doc = Doc()
        lock = padlock(doc)
        out = recolor(svg, _locked)
        # Padlock gradients get their own ids so they never clash with the icon's.
        defs = "".join(doc.defs).replace('id="g', 'id="lk').replace("url(#g", "url(#lk")
        lock = lock.replace("url(#g", "url(#lk")
        return out.replace("</defs>", defs + "</defs>", 1).replace("</svg>", lock + "</svg>")
    raise ValueError(f"unknown state {state}")

