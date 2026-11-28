"""Termite icon entries (docs/TERMITES.md), merged into catalog.py.

Termites reuse the creature glyphs with their own palettes (ivory chitin and
rust heads, blood-red larvae, a pale moth) and distinct parameters, so no
two icons share a silhouette. Pupae, pools, buildings, heroes, abilities and
mutations use the data-driven defaults (defaults.py: marked glyphs)."""

FACTION = "#d8b48a"  # ivory clay

CREATURES = {
    "termite": {"mandible": ("#e0a060", "#5a240a"), "body": ("#efe2c4", "#7a6040"), "dark": ("#8a5a30", "#2a1608"),
                "light": "#fff6e0", "eye": ("#6a5a48", "#1a1208"), "leg": "#a08060"},
    "termite_mud": {"mandible": ("#c08050", "#4a1c08"), "body": ("#a07a52", "#3a2410"), "dark": ("#5a3a20", "#1a0c04"),
                    "light": "#e8c8a0", "eye": ("#4a3a2a", "#100804"), "leg": "#6a4a2a"},
    "bloodworm": {"mandible": ("#ff8a6a", "#5a0a04"), "body": ("#d8302a", "#4a0404"), "dark": ("#6a0a08", "#1a0202"),
                  "light": "#ffa090", "eye": ("#1a0a08", "#000000"), "leg": "#7a1010"},
    "moth": {"body": ("#f4ecd4", "#8a7a5a"), "dark": ("#9a8a6a", "#2a2010"), "light": "#ffffff",
             "eye": ("#9ad8ff", "#1a4a6a"), "leg": "#a89878"},
}

# id -> (glyph, params, creature palette)
UNITS = {
    "termite_worker": ("ant_head", {"mandibles": "small", "prop": "crumb", "size": 0.86, "droop": 0.15}, "termite"),
    "termite_soldier": ("ant_head", {"mandibles": "huge", "crest": True, "collar": True, "size": 1.08}, "termite"),
    "termite_nasute": ("ant_head", {"mandibles": "tiny", "collar": True, "size": 0.94, "droop": 0.3}, "termite"),
    "termite_nurse": ("ant_head", {"mandibles": "small", "prop": "nursedrop", "size": 0.9}, "termite"),
    "termite_queens_guard": ("ant_head", {"mandibles": "huge", "spikes": 4, "crest": True, "collar": True}, "termite"),
    "termite_super_king": ("ant_head", {"mandibles": "huge", "spikes": 5, "crest": True, "size": 1.12}, "termite"),
    "termite_mud_mason": ("ant_side", {"gaster": "jelly", "length": 1.15}, "termite_mud"),
    "termite_bombardier": ("ant_side", {"gaster": "fire", "length": 0.9}, "termite"),
    "termite_acid_sprayer": ("ant_side", {"gaster": "acid", "length": 1.45}, "termite_mud"),
    "termite_bloodworm": ("ant_side", {"legs": "run", "length": 1.6}, "bloodworm"),
    "termite_spine_caterpillar": ("ant_side", {"legs": "walk", "length": 1.5}, "termite"),
    "termite_maggot": ("ant_side", {"legs": "walk", "length": 1.2}, "termite"),
    "termite_earthworm": ("ant_side", {"legs": "run", "length": 1.8}, "termite_mud"),
    "termite_alate": ("bee", {"pose": "alate"}, "termite"),
    "termite_parasitoid_wasp": ("bee", {"pose": "parasitoid"}, "bloodworm"),
    "termite_dust_moth": ("bee", {"pose": "moth"}, "moth"),
    "termite_mound_beetle": ("beetle_front", {"horn": "mound"}, "termite_mud"),
}

PREFIXES = ("termite_", "mut_termite_", "tq_", "ma_", "bm_", "hero_termite", "hero_mound_architect",
            "hero_bloodworm_matriarch")


def owns(id_: str) -> bool:
    """Termite ids draw their default dot codes from their own pool, so adding the race
    never renumbers (restyles) another race's default icons."""
    return id_.startswith(PREFIXES)
