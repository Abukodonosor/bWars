"""Centipede and wasp icon entries (docs/CENTIPEDES.md, docs/WASPS.md), merged into catalog.py.

Like the termites: creature glyphs with race palettes (sickly green and rust
centipedes, amber-black-bone wasps), every other new id drawn from this
module's own default dot-code pool so adding the races never restyles an
existing icon. Ids that already had icons on master (the pending centipede
heroes, the Hornet Warlord) stay in the shared pool for the same reason."""

FACTIONS = {"centipedes": "#9ab83a", "wasps": "#f0b020"}

CREATURES = {
    "centipede": {"mandible": ("#e07a3a", "#4a1a06"), "body": ("#8aa83a", "#24300a"), "dark": ("#5a3a14", "#1a0c04"),
                  "light": "#d8f080", "eye": ("#2a2a10", "#050502"), "leg": "#a0602a"},
    "millipede": {"mandible": ("#c08a4a", "#3a1a06"), "body": ("#8a4a1e", "#2a1206"), "dark": ("#4a5a1a", "#101804"),
                  "light": "#e8b070", "eye": ("#2a1a0a", "#050302"), "leg": "#6a3a16"},
    "wasp": {"body": ("#f4b020", "#8a5004"), "dark": ("#1a1208", "#050302"), "light": "#fff0b0",
             "eye": ("#2a2018", "#050302"), "leg": "#d8ccb0", "mandible": ("#f0d090", "#5a3a08")},
    "paper_wasp": {"body": ("#b8b4aa", "#5a564e"), "dark": ("#1e1810", "#050302"), "light": "#f0ece0",
                   "eye": ("#3a2a18", "#050302"), "leg": "#d8ccb0", "mandible": ("#e0c890", "#4a3008")},
    "martyr": {"body": ("#ff7a2a", "#6a1a04"), "dark": ("#2a0a04", "#050100"), "light": "#ffc090",
               "eye": ("#ff4a1a", "#4a0a02"), "leg": "#d8ccb0", "mandible": ("#ffb070", "#5a1a04")},
    "tender": {"body": ("#f0d070", "#8a6a20"), "dark": ("#3a2a10", "#0a0602"), "light": "#fff8d0",
               "eye": ("#7ad06a", "#1a4a10"), "leg": "#d8ccb0", "mandible": ("#f0e0a0", "#5a4a10")},
    "giant_hornet": {"body": ("#c8661a", "#3a1404"), "dark": ("#1a0804", "#030100"), "light": "#ffb060",
                     "eye": ("#ff2a10", "#3a0402"), "leg": "#a87a3a", "mandible": ("#ff9040", "#4a1404")},
    "hornet": {"body": ("#e08a1a", "#5a2a04"), "dark": ("#3a1408", "#0a0402"), "light": "#ffd080",
               "eye": ("#5a1a08", "#100402"), "leg": "#c0904a", "mandible": ("#ffb060", "#5a2004")},
}

# id -> (glyph, params, creature palette)
UNITS = {
    "centipede_grub": ("ant_side", {"legs": "walk", "length": 1.253}, "centipede"),
    "centipede_redhead": ("ant_side", {"legs": "run", "length": 1.706}, "centipede"),
    "centipede_scutigera": ("ant_side", {"legs": "run", "length": 1.909}, "millipede"),
    "centipede_lithobius": ("ant_head", {"mandibles": "huge", "droop": 0.35, "size": 1.012}, "centipede"),
    "centipede_venom_spitter": ("ant_side", {"gaster": "acid", "length": 1.615}, "centipede"),
    "centipede_spore_mortar": ("ant_side", {"gaster": "fire", "legs": "run", "length": 1.718}, "millipede"),
    "centipede_velvet_worm": ("ant_side", {"gaster": "jelly", "length": 1.621}, "centipede"),
    "centipede_bloat_millipede": ("ant_side", {"gaster": "fire", "length": 1.324}, "millipede"),
    "centipede_armored_millipede": ("ant_head", {"mandibles": "huge", "crest": True, "collar": True, "size": 1.087}, "millipede"),
    "centipede_symbiote_medic": ("ant_head", {"mandibles": "small", "prop": "nursedrop", "size": 0.910}, "centipede"),
    "centipede_lacewing": ("bee", {"pose": "lacewing"}, "centipede"),
    "centipede_glider": ("ant_side", {"legs": "run", "length": 2.0, "gaster": "jelly"}, "millipede"),
    "centipede_brood_carrier": ("ant_side", {"gaster": "jelly", "length": 1.333}, "millipede"),
    "centipede_leviathan": ("ant_head", {"mandibles": "huge", "spikes": 4, "crest": True, "size": 1.136}, "centipede"),
    "centipede_super_leviathan": ("ant_head", {"mandibles": "huge", "spikes": 5, "crest": True, "size": 1.179}, "millipede"),
    "centipede_segmentling": ("ant_side", {"legs": "run", "length": 1.142}, "millipede"),
    "wasp_worker": ("ant_head", {"mandibles": "small", "prop": "crumb", "size": 0.905}, "paper_wasp"),
    "wasp_paper_guard": ("ant_head", {"mandibles": "huge", "crest": True, "collar": True, "size": 1.108}, "paper_wasp"),
    "wasp_sting_lancer": ("ant_side", {"gaster": "acid", "length": 1.051}, "wasp"),
    "wasp_mud_dauber": ("ant_side", {"gaster": "jelly", "length": 1.454}, "hornet"),
    "wasp_potter": ("ant_side", {"gaster": "acid", "length": 1.257}, "paper_wasp"),
    "wasp_comb_nurse": ("ant_head", {"mandibles": "small", "prop": "nursedrop", "size": 0.960}, "paper_wasp"),
    "wasp_spider_hunter": ("ant_head", {"mandibles": "huge", "droop": 0.3, "size": 1.063}, "hornet"),
    "wasp_larva": ("ant_side", {"legs": "walk", "length": 1.366}, "paper_wasp"),
    "wasp_yellowjacket": ("bee", {"pose": "yellowjacket"}, "wasp"),
    "wasp_martyr": ("bee", {"pose": "martyr"}, "martyr"),
    "wasp_nectar_tender": ("bee", {"pose": "tender"}, "tender"),
    "wasp_hornet": ("bee", {"pose": "hornet"}, "hornet"),
    "wasp_giant_hornet": ("bee", {"pose": "giant_hornet"}, "giant_hornet"),
    "wasp_super_empress": ("bee", {"pose": "empress"}, "paper_wasp"),
}

PREFIXES = ("centipede_", "mut_centipede_", "wasp_", "mut_wasp_", "wq_", "warlord_", "hero_centipede_warlord",
            "hero_wasp_queen", "super_centipedes", "super_wasps")
EXTRA = {
    "ant_major_war_cry", "spider_tarantula_challenge", "termite_guard_challenge",
    "trait_shed_rings", "trait_millipede_plates", "trait_cistern_venom", "trait_slime_skin", "trait_rot_oil",
    "trait_old_molts", "trait_leviathan_blood", "trait_spiral_tuning", "trait_guard_paper", "trait_raider_stripes",
    "trait_barbed_venom", "trait_potter_clay", "trait_kiln_fired", "trait_swollen_sac", "trait_throne_bulk",
    "trait_spire_memory",
}


def owns(id_: str) -> bool:
    """New-race ids draw their default dot codes from their own pool (checked before the termites)."""
    return id_.startswith(PREFIXES) or id_ in EXTRA


def ability_faction(id_: str) -> str:
    if id_.startswith(("centipede_", "warlord_")):
        return "centipedes"
    if id_.startswith(("wasp_", "wq_")):
        return "wasps"
    return ""
