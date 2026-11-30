"""Hand-picked icon tables: unit and building glyphs, command card orders,
resources, buffs and UI marks (read by catalog.py)."""

from __future__ import annotations

import catalog_parasites
import catalog_races
import catalog_termites

UNITS = {
    "ant_worker": ("ant_head", {"mandibles": "small", "prop": "crumb"}),
    "ant_soldier": ("ant_head", {"mandibles": "big", "crest": True}),
    "ant_major": ("ant_head", {"mandibles": "huge", "spikes": 3, "crest": True}),
    "ant_broodling": ("ant_head", {"mandibles": "tiny", "size": 0.72, "prop": "eggshell"}),
    "ant_spitter": ("ant_side", {"gaster": "acid"}),
    "red_fire_spitter": ("ant_side", {"gaster": "fire"}),
    "yellow_runner": ("ant_side", {"legs": "run", "length": 1.3}),
    "ant_rhino_beetle": ("beetle_front", {}),
    "spider_spiderling": ("spider_face", {"size": 0.82, "eye": 7.0, "prop": "silkball"}),
    "spider_hatchling": ("spider_face", {"size": 0.6, "eye": 7.5, "prop": "eggshell"}),
    "spider_weaver": ("spider_top", {"marking": "chevrons", "thread": True, "slim": True}),
    "spider_widow": ("spider_top", {"marking": "hourglass", "legs_len": 1.1}),
    "spider_trapdoor": ("trapdoor_peek", {}),
    "spider_giant_tarantula": ("spider_face", {"fangs": "huge", "fur": True, "bands": True}),
    "ant_nurse": ("ant_head", {"mandibles": "small", "prop": "nursedrop"}),
    "ant_jelly_carrier": ("ant_side", {"gaster": "jelly"}),
    "spider_silk_healer": ("spider_top", {"marking": "cross"}),
    "spider_cocoon_tender": ("spider_face", {"size": 0.9, "prop": "cocoon"}),
}

UNIT_CREATURE = {
    "ant_rhino_beetle": "beetle", "spider_widow": "widow", "spider_giant_tarantula": "tarantula",
    "spider_weaver": "weaver", "spider_silk_healer": "weaver",
}

# Termites (catalog_termites.py): own palettes, distinct parameters.
UNITS.update({k: (g, prm) for k, (g, prm, _c) in catalog_termites.UNITS.items()})
UNIT_CREATURE.update({k: c for k, (_g, _prm, c) in catalog_termites.UNITS.items()})
# Centipedes and wasps (catalog_races.py), the same way.
UNITS.update({k: (g, prm) for k, (g, prm, _c) in catalog_races.UNITS.items()})
UNIT_CREATURE.update({k: c for k, (_g, _prm, c) in catalog_races.UNITS.items()})
# Parasites (catalog_parasites.py), own pool.
UNITS.update({k: (g, prm) for k, (g, prm, _c) in catalog_parasites.UNITS.items()})
UNIT_CREATURE.update({k: c for k, (_g, _prm, c) in catalog_parasites.UNITS.items()})

BUILDINGS = {
    "ant_hive": ("hive", {}),
    "ant_house": ("fungus_garden", {}),
    "ant_feeder": ("feeder", {"style": "ant"}),
    "ant_chitin_forge": ("chitin_forge", {}),
    "ant_venom_nest": ("nest_mound", {"emblem": "acid"}),
    "red_ember_nest": ("nest_mound", {"emblem": "fire"}),
    "ant_caste_chamber": ("caste_chamber", {}),
    "ant_beetle_pen": ("beetle_pen", {}),
    "ant_royal_altar": ("royal_altar", {"style": "ant"}),
    "ant_upgrade_spire": ("spire", {"style": "ant"}),
    "ant_spitter_mound": ("spitter_tower", {}),
    "ant_tunnel_entrance": ("tunnel", {"style": "plain"}),
    "yellow_tunnel_mouth": ("tunnel", {"style": "mouth"}),
    "yellow_tunnel_network": ("tunnel", {"style": "network"}),
    "neutral_burrow_entrance": ("tunnel", {"style": "stone"}),
    "spider_nest": ("web_nest", {}),
    "spider_house": ("cocoon_larder", {}),
    "spider_silk_loom": ("silk_loom", {}),
    "spider_venom_den": ("venom_den", {}),
    "spider_ambush_burrow": ("ambush_burrow", {}),
    "spider_brood_throne": ("brood_throne", {}),
    "spider_shrine": ("obelisk", {}),
    "spider_upgrade_spire": ("spire", {"style": "spider"}),
    "spider_silk_tunnel": ("tunnel", {"style": "silk"}),
    "spider_web_trap": ("web_trap", {}),
}

# Command card orders: the action ids used by client/scripts/ui/command_card.gd.
ORDERS = {
    "move": ("order", {"what": "move"}),
    "stop": ("order", {"what": "stop"}),
    "hold": ("order", {"what": "hold"}),
    "attack": ("order", {"what": "attack"}),
    "patrol": ("order", {"what": "patrol"}),
    "gather": ("order", {"what": "gather"}),
    "build_page": ("order", {"what": "build"}),
    "mutate_page": ("order", {"what": "mutate"}),
    "burrow": ("dig", {"way": "down", "who": "order"}),
    "unburrow": ("dig", {"way": "up", "who": "order"}),
    "rally": ("order", {"what": "rally"}),
    "spellbook_page": ("order", {"what": "spellbook"}),
    "learn_page": ("order", {"what": "learn"}),
    "back": ("order", {"what": "back"}),
    "cancel": ("order", {"what": "cancel"}),
    "cancel_cocoon": ("order_cancel_cocoon", {}),
    "surround": ("order_surround", {}),
    "follow": ("order_follow", {}),
    "force_attack": ("order_force_attack", {}),
    "demolish": ("order_demolish", {}),
}

RESOURCES = ("food", "minerals", "supply", "time")

# Buff icons keyed by effect: see icon_library.gd buff_icon_id().
BUFFS = {
    "armor_up": "good", "armor_down": "bad", "attack_speed_up": "good", "attack_speed_down": "bad",
    "damage_up": "good", "damage_down": "bad", "regen_up": "good", "regen_down": "bad", "haste": "good",
    "slow": "bad", "stun": "bad", "root": "bad", "poison": "bad", "burn": "bad", "grounded": "bad",
    "reveal": "bad", "stealth": "good", "burrowed": "good",
}

UI = ("lock", "learn", "skill_point", "autocast", "empty", "unknown")
