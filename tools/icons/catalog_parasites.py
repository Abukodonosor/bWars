"""Parasite icon entries (docs/PARASITES.md), merged into catalog.py.

Creature glyphs with parasite palettes: dried-blood ticks, pale lice, rust bed
bugs, bile-green leeches and fleas. Every other parasite id (buildings, heroes,
abilities, mutations, traits) draws its default dot code from this module's own
pool, started high, so adding the race never restyles an existing icon."""

FACTIONS = {"parasites": "#a3243a"}
POOL_START = 800

CREATURES = {
    "tick": {"mandible": ("#c0504a", "#3a0806"), "body": ("#8e1c24", "#2a0406"), "dark": ("#2a1410", "#080302"),
             "light": "#e08070", "eye": ("#1a0a08", "#000000"), "leg": "#4a2a20"},
    "louse": {"mandible": ("#e0c0b8", "#5a3a34"), "body": ("#e8d0c8", "#8a6a64"), "dark": ("#9a6a60", "#3a1a16"),
              "light": "#fff4f0", "eye": ("#6a1a14", "#1a0402"), "leg": "#c0a098"},
    "flea": {"mandible": ("#b8a040", "#3a3006"), "body": ("#6a3a1a", "#1e0e04"), "dark": ("#2a1a0a", "#060302"),
             "light": "#d8b070", "eye": ("#c8e040", "#2a3a04"), "leg": "#8a5a2a"},
    "leech": {"mandible": ("#c8d040", "#3a4006"), "body": ("#4a5a1a", "#141a04"), "dark": ("#2a1a10", "#060302"),
              "light": "#c8f060", "eye": ("#e04030", "#3a0402"), "leg": "#6a7a2a"},
    "bed_bug": {"mandible": ("#d06a3a", "#4a1406"), "body": ("#a8401e", "#3a0e04"), "dark": ("#4a1a0a", "#100402"),
                "light": "#f0a070", "eye": ("#1a0a04", "#000000"), "leg": "#6a2a14"},
    "mosquito": {"body": ("#5a4a44", "#1a1210"), "dark": ("#1a1010", "#050302"), "light": "#e8d8d0",
                 "eye": ("#e02a1a", "#3a0402"), "leg": "#d8c8c0", "mandible": ("#c03030", "#3a0606")},
}

# id -> (glyph, params, creature palette)
UNITS = {
    "parasite_louse": ("ant_head", {"mandibles": "small", "prop": "crumb", "size": 0.82, "droop": 0.05}, "louse"),
    "parasite_biting_louse": ("ant_side", {"legs": "run", "length": 0.95}, "louse"),
    "parasite_transfuser": ("ant_head", {"mandibles": "tiny", "prop": "nursedrop", "size": 0.88}, "louse"),
    "parasite_seed_tick": ("spider_face", {"fangs": "small", "size": 0.8, "eye": 4.0}, "tick"),
    "parasite_tick_nymph": ("spider_face", {"fangs": "small", "size": 0.95, "eye": 3.0, "prop": "cocoon"}, "tick"),
    "parasite_armoured_tick": ("spider_face", {"fangs": "big", "size": 1.05, "eye": 4.5, "tiara": 2}, "tick"),
    "parasite_burst_tick": ("spider_face", {"fangs": "small", "size": 0.9, "venom": True}, "tick"),
    "parasite_bloated_tick": ("spider_top", {"marking": "chevrons", "legs_len": 0.7}, "tick"),
    "parasite_behemoth_tick": ("spider_face", {"fangs": "big", "size": 1.15, "eye": 5.0, "tiara": 4}, "tick"),
    "parasite_super_blood_queen": ("spider_face", {"fangs": "big", "size": 1.2, "eye": 6.5, "tiara": 5, "fur": True}, "tick"),
    "parasite_dart_flea": ("ant_side", {"gaster": "acid", "legs": "run", "length": 1.1}, "flea"),
    "parasite_plague_doctor": ("ant_head", {"mandibles": "tiny", "prop": "nursedrop", "size": 0.98, "droop": 0.4}, "flea"),
    "parasite_bile_leech": ("ant_side", {"gaster": "jelly", "legs": "walk", "length": 1.75}, "leech"),
    "parasite_bed_bug": ("beetle_front", {"horn": "bedbug"}, "bed_bug"),
    "parasite_giant_mosquito": ("bee", {"pose": "mosquito"}, "mosquito"),
}

PREFIXES = ("parasite_", "mut_parasite_", "tm_", "fp_", "hero_tick_matriarch", "hero_flea_prince", "super_parasites")
EXTRA = {"trait_nursery_barbs", "trait_louse_claws", "trait_spring_pads", "trait_leech_slime", "trait_bile_gut",
         "trait_shed_scutum", "trait_engorged", "trait_gland_tuning"}


def owns(id_: str) -> bool:
    return id_.startswith(PREFIXES) or id_ in EXTRA


def ability_faction(id_: str) -> str:
    return "parasites" if id_.startswith(("parasite_", "tm_", "fp_")) else ""
