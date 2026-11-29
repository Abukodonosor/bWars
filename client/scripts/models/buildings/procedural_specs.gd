## Spec table for buildings that have no hand-made model script: id ->
## [shape, palette, glow, size]. procedural_building.gd turns a row into a
## distinct model (shape from the role, materials from the faction), so no
## building id ever falls back to the generic red-cylinder placeholder.
## A hand-made script in model_registry wins; delete the row when one lands.
## Ids not listed here are inferred from id keywords (see infer()).
extends RefCounted

## Shapes: spire, cluster, chimney, hole, thorn_wall, paper_nest, mound, hollow_log,
## boulder, crystals, sacs, web, cup, camp, comb_block.
const SPECS := {
	# Bees: wax and honey (bee_hive has its own model).
	"bee_honeycomb": ["comb_block", "bees", Color("ffb000"), 0.9],
	"bee_nectar_feeder": ["cup", "bees", Color("ffd84a"), 0.85],
	"bee_royal_cell": ["sacs", "bees", Color("ff9a2a"), 0.9],
	"bee_royal_jelly_lab": ["sacs", "bees", Color("fff0a0"), 0.95],
	"bee_stinger_barracks": ["paper_nest", "bees", Color("ff6a1a"), 0.95],
	"bee_upgrade_spire": ["spire", "bees", Color("ffcf40"), 0.9],
	"bee_watch_tower": ["spire", "bees", Color("ff8a2a"), 0.75],
	"bee_wax_forge": ["chimney", "bees", Color("ff7a10"), 0.9],
	# Ants (curated roster: towers, healer, siege).
	"ant_mutation_tower": ["spire", "ants", Color("c06aff"), 1.0],
	"ant_skyguard_tower": ["spire", "ants", Color("5ab8ff"), 0.72],
	"ant_healing_den": ["hole", "ants", Color("9dff6a"), 0.85],
	"ant_siege_workshop": ["chimney", "ants", Color("ff9040"), 0.95],
	# Spiders.
	"spider_web_spire": ["spire", "spiders", Color("4fe3d0"), 0.8],
	"spider_mutation_tower": ["spire", "spiders", Color("c06aff"), 1.0],
	"spider_healing_cocoon": ["sacs", "spiders", Color("9dff6a"), 0.85],
	"spider_siege_loom": ["chimney", "spiders", Color("ff9040"), 0.95],
	# Termites: saliva-cemented clay, ivory bone trim, rust and fungus glow.
	"termite_mound_cathedral": ["cathedral", "termites", Color("ffb060"), 1.0],
	"termite_clay_chamber": ["cluster", "termites", Color("ffd08a"), 0.9],
	"termite_fungus_farm": ["sacs", "termites", Color("b6ff7a"), 0.85],
	"termite_soldier_gallery": ["mound", "termites", Color("ff7a3a"), 0.95],
	"termite_nursery": ["sacs", "termites", Color("ff4a3a"), 0.9],
	"termite_acid_vault": ["chimney", "termites", Color("a8ff40"), 0.85],
	"termite_nuptial_spire": ["spire", "termites", Color("ffe0a0"), 0.95],
	"termite_mutation_tower": ["spire", "termites", Color("c06aff"), 1.0],
	"termite_upgrade_spire": ["spire", "termites", Color("ffcf40"), 0.9],
	"termite_cocoon_chamber": ["sacs", "termites", Color("e8f0ff"), 0.95],
	"termite_saliva_crypt": ["hole", "termites", Color("9dff6a"), 0.85],
	"termite_acid_cannon_mound": ["chimney", "termites", Color("ff9040"), 0.95],
	"termite_royal_cell": ["mound", "termites", Color("ff3a5a"), 1.0],
	"termite_mud_wall": ["mud_wall", "termites", Color(0, 0, 0, 0), 0.6],
	"termite_spine_tower": ["spire", "termites", Color("ff6a2a"), 0.72],
	# Centipedes (curated additions: tower, siege, healer, wall).
	"centipede_mutation_tower": ["spire", "centipedes", Color("c06aff"), 1.0],
	"centipede_mortar_warren": ["chimney", "centipedes", Color("ff9040"), 0.95],
	"centipede_symbiont_bath": ["hole", "centipedes", Color("9dff6a"), 0.85],
	"centipede_chitin_palisade": ["thorn_wall", "centipedes", Color(0, 0, 0, 0), 0.6],
	# Wasps: grey paper comb, amber and black trim, bone struts.
	"wasp_paper_nest": ["paper_nest", "wasps", Color("ffb020"), 1.0],
	"wasp_paper_cell": ["comb_block", "wasps", Color("ffd070"), 0.85],
	"wasp_nectar_cache": ["cup", "wasps", Color("ffd84a"), 0.85],
	"wasp_guard_comb": ["comb_block", "wasps", Color("ff7a1a"), 0.95],
	"wasp_raider_comb": ["paper_nest", "wasps", Color("ffd040"), 0.85],
	"wasp_sting_gallery": ["comb_block", "wasps", Color("ff5a2a"), 0.9],
	"wasp_potter_cell": ["sacs", "wasps", Color("c08a50"), 0.85],
	"wasp_mud_kiln": ["chimney", "wasps", Color("ff9040"), 0.95],
	"wasp_royal_comb": ["sacs", "wasps", Color("fff0a0"), 0.95],
	"wasp_mutation_tower": ["spire", "wasps", Color("c06aff"), 1.0],
	"wasp_paper_spire": ["spire", "wasps", Color("ffcf40"), 0.9],
	"wasp_nectar_hall": ["cluster", "wasps", Color("9dff6a"), 0.85],
	"wasp_hornet_throne": ["paper_nest", "wasps", Color("ff3a1a"), 1.0],
	"wasp_paper_wall": ["mud_wall", "wasps", Color(0, 0, 0, 0), 0.6],
	"wasp_sting_turret": ["spire", "wasps", Color("ff6a2a"), 0.72],
	# Parasites (docs/PARASITES.md): cysts on a host, skin, veins, blood and bile.
	"parasite_host_mound": ["ps_host_mound", "parasites", Color("ff2a1a"), 1.0],
	"parasite_egg_clutch": ["ps_egg_clutch", "parasites", Color("ffe8d0"), 0.9],
	"parasite_blood_pool": ["ps_blood_pool", "parasites", Color("ff1a10"), 0.85],
	"parasite_tick_nursery": ["ps_tick_nursery", "parasites", Color("ff5a4a"), 0.95],
	"parasite_louse_warren": ["ps_louse_warren", "parasites", Color("ffb0a0"), 0.9],
	"parasite_flea_pit": ["ps_flea_pit", "parasites", Color("ff7a2a"), 0.9],
	"parasite_leech_bog": ["ps_leech_bog", "parasites", Color("c8f040"), 0.9],
	"parasite_bile_cyst": ["ps_bile_cyst", "parasites", Color("c8f040"), 0.95],
	"parasite_engorgement_sac": ["ps_engorgement_sac", "parasites", Color("ff1a3a"), 1.0],
	"parasite_mosquito_mire": ["ps_mosquito_mire", "parasites", Color("ff4a3a"), 0.95],
	"parasite_molting_cyst": ["ps_molting_cyst", "parasites", Color("c06aff"), 1.0],
	"parasite_gland_spire": ["ps_gland_spire", "parasites", Color("ffcf40"), 0.9],
	"parasite_transfusion_sac": ["ps_transfusion_sac", "parasites", Color("ff6a6a"), 0.85],
	"parasite_tissue_wall": ["ps_tissue_wall", "parasites", Color(0, 0, 0, 0), 0.6],
	"parasite_saliva_spitter": ["ps_saliva_spitter", "parasites", Color("e0ff60"), 0.72],
	# Neutrals (map camps, creeps, obstacles).
	"neutral_tavern": ["hollow_log", "neutral", Color("ffb347"), 1.0],
	"neutral_ant_mound": ["mound", "neutral", Color("ff5a1f"), 0.95],
	"neutral_aphid_farm": ["sacs", "neutral", Color("9dff6a"), 0.85],
	"neutral_bat_roost": ["hollow_log", "neutral", Color("9b7bff"), 0.9],
	"neutral_beetle_merc_den": ["camp", "neutral", Color("4fe3d0"), 1.0],
	"neutral_bird_feeder": ["cup", "neutral", Color("e8d26a"), 0.9],
	"neutral_boulder": ["boulder", "neutral", Color(0, 0, 0, 0), 1.0],
	"neutral_bramble": ["thorn_wall", "neutral", Color("b23a5a"), 0.85],
	"neutral_crystal_cache": ["crystals", "neutral", Color("5ab8ff"), 0.85],
	"neutral_fallen_log": ["hollow_log", "neutral", Color(0, 0, 0, 0), 1.0],
	"neutral_giant_web": ["web", "neutral", Color("cfe8ff"), 1.0],
	"neutral_honey_pot": ["cup", "neutral", Color("ffa020"), 0.9],
	"neutral_hornet_hive": ["paper_nest", "neutral", Color("ff3b1a"), 1.0],
	"neutral_mole_hill": ["hole", "neutral", Color(0, 0, 0, 0), 1.0],
	"neutral_parasite_gall": ["sacs", "neutral", Color("c06aff"), 0.85],
	"neutral_spider_egg_sacs": ["sacs", "neutral", Color("e0f0ff"), 0.85],
	"neutral_spore_mound": ["mound", "neutral", Color("e8d26a"), 0.9],
	"neutral_termite_mound": ["mound", "neutral", Color("ff9040"), 1.0],
	"neutral_thorn_wall": ["thorn_wall", "neutral", Color(0, 0, 0, 0), 1.0],
	"neutral_wasp_merc_nest": ["camp", "neutral", Color("ffd84a"), 1.0],
	"neutral_wasp_nest": ["paper_nest", "neutral", Color("ffcf40"), 0.9],
	"neutral_worm_castings": ["hole", "neutral", Color("d07a9a"), 0.9],
}

## Keyword -> shape, first hit wins; used for ids with no row.
const KEYWORDS := [
	["tower", "spire"], ["spire", "spire"], ["turret", "spire"], ["house", "cluster"], ["larder", "cluster"],
	["comb", "comb_block"], ["forge", "chimney"], ["smelt", "chimney"], ["tunnel", "hole"], ["burrow", "hole"],
	["mouth", "hole"], ["pit", "hole"], ["wall", "thorn_wall"], ["thorn", "thorn_wall"], ["bramble", "thorn_wall"],
	["nest", "paper_nest"], ["hive", "paper_nest"], ["barracks", "paper_nest"], ["mound", "mound"],
	["den", "camp"], ["camp", "camp"], ["tavern", "hollow_log"], ["log", "hollow_log"], ["boulder", "boulder"], ["rock", "boulder"],
	["crystal", "crystals"], ["cache", "crystals"], ["web", "web"], ["feeder", "cup"], ["pot", "cup"],
	["altar", "sacs"], ["shrine", "sacs"], ["lab", "sacs"], ["cell", "sacs"], ["egg", "sacs"], ["chamber", "cluster"],
]

const PALETTE_PREFIX := {"bee_": "bees", "spider_": "spiders", "ant_": "ants", "red_": "ants", "yellow_": "ants",
	"centipede_": "centipedes", "termite_": "termites", "wasp_": "wasps", "parasite_": "parasites", "neutral_": "neutral"}


static func has(id: String) -> bool:
	return SPECS.has(id)


## [shape, palette, glow, size] for any id: the table row, else inferred.
static func spec_for(id: String) -> Array:
	if SPECS.has(id):
		return SPECS[id]
	return [infer(id), palette_of(id), Color(0, 0, 0, 0), 0.9]


static func infer(id: String) -> String:
	for kw: Array in KEYWORDS:
		if id.contains(kw[0]):
			return kw[1]
	return "cluster"


static func palette_of(id: String) -> String:
	for prefix: String in PALETTE_PREFIX:
		if id.begins_with(prefix):
			return PALETTE_PREFIX[prefix]
	return "neutral"
