## Spec table for buildings that have no hand-made model script: id ->
## [shape, palette, glow, size, opts?]. procedural_building.gd turns a row into a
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
	# Race shapes (docs/building_identity.md): each race its own scripts,
	# race_shapes_<race>.gd; the 5th element is the shape's opts.
	# Ants: packed soil, resin, plant fibre, amber.
	"ant_mutation_tower": ["ant_brood_spire", "ants", Color("ffa040"), 1.0],
	"ant_skyguard_tower": ["ant_flak_mound", "ants", Color("c8ff40"), 0.72],
	"ant_healing_den": ["ant_nurse_gallery", "ants", Color("9dff6a"), 0.85],
	"ant_siege_workshop": ["ant_sapper_pit", "ants", Color("ff9040"), 0.95],
	"ant_satellite_hill": ["ant_satellite_hill", "ants", Color("ffb347"), 1.0],
	# Spiders: silk, bone, basalt, violet.
	"spider_web_spire": ["spi_mast", "spiders", Color("4fe3d0"), 0.8, {"h": 4.0, "guys": 4}],
	"spider_web_hub": ["spi_mast", "spiders", Color("9b7bff"), 0.5, {"h": 2.2, "guys": 7}],
	"spider_mutation_tower": ["spi_crucible", "spiders", Color("c06aff"), 0.9],
	"spider_healing_cocoon": ["spi_cocoon_ward", "spiders", Color("9dff6a"), 0.85],
	"spider_siege_loom": ["spi_siege_frame", "spiders", Color("ff9040"), 0.95],
	"spider_web_larder": ["spi_larder", "spiders", Color("b49bff"), 0.85],
	"spider_snare_line": ["spi_snare", "spiders", Color("9b7bff"), 0.5],
	# Termites: pale clay and mud, chimneys, rust, bone.
	"termite_mound_cathedral": ["cathedral", "termites", Color("ffb060"), 1.0],
	"termite_cathedral_nave": ["ter_cathedral_level", "termites", Color("ffc070"), 1.0, {"level": 2}],
	"termite_cathedral_crown": ["ter_cathedral_level", "termites", Color("ffd890"), 1.0, {"level": 3}],
	"termite_clay_chamber": ["ter_dome", "termites", Color("ffd08a"), 1.0, {"h": 1.3, "bulges": 3}],
	"termite_royal_cell": ["ter_dome", "termites", Color("ff3a5a"), 1.0, {"h": 2.6, "bulges": 4, "sacs": 5}],
	"termite_nursery": ["ter_dome", "termites", Color("ff4a3a"), 0.9, {"h": 1.8, "bulges": 2, "sacs": 5}],
	"termite_cocoon_chamber": ["ter_dome", "termites", Color("e8f0ff"), 0.95, {"h": 2.1, "bulges": 5, "cocoons": 4}],
	"termite_ventilation_shaft": ["ter_stack", "termites", Color("9dff6a"), 0.85, {"n": 5, "h": 3.0}],
	"termite_acid_vault": ["ter_stack", "termites", Color("a8ff40"), 0.85, {"n": 3, "h": 1.8}],
	"termite_mutation_tower": ["ter_stack", "termites", Color("c06aff"), 0.95, {"n": 1, "h": 3.2}],
	"termite_upgrade_spire": ["ter_blade", "termites", Color("ffcf40"), 0.9, {"h": 4.4}],
	"termite_nuptial_spire": ["ter_blade", "termites", Color("ffe0a0"), 0.95, {"h": 3.6, "slits": 6}],
	"termite_soldier_gallery": ["ter_gallery", "termites", Color("ff7a3a"), 0.95],
	"termite_acid_cannon_mound": ["ter_gallery", "termites", Color("ff9040"), 0.95, {"barrel": true}],
	"termite_fungus_farm": ["ter_gallery", "termites", Color("b6ff7a"), 0.85, {"caps": 4}],
	"termite_mud_wall": ["mud_wall", "termites", Color(0, 0, 0, 0), 0.6],
	"termite_spine_tower": ["ter_turret", "termites", Color("ff6a2a"), 0.72],
	# Centipedes: dark pits, ribbed hatches, rust, green glow.
	"centipede_mutation_tower": ["cen_molt_tower", "centipedes", Color("5cffb0"), 1.0],
	"centipede_mortar_warren": ["cen_mortar", "centipedes", Color("ff9040"), 0.95],
	"centipede_symbiont_bath": ["cen_pit", "centipedes", Color("9dff6a"), 0.9, {"r": 1.3, "ribs": 10, "pool": true}],
	"centipede_glow_spring": ["cen_pit", "centipedes", Color("5cffb0"), 0.75, {"r": 0.9, "ribs": 6, "pool": true, "worms": 6}],
	"centipede_burrow_hatch": ["cen_pit", "centipedes", Color("5cffb0"), 0.5, {"r": 0.6, "ribs": 6, "lid": true}],
	"centipede_chitin_palisade": ["cen_palisade", "centipedes", Color(0, 0, 0, 0), 0.6],
	# Wasps: grey paper comb, yellow and black bands, amber.
	"wasp_paper_nest": ["wsp_nest", "wasps", Color("ffb020"), 1.0],
	"wasp_paper_cell": ["wsp_comb", "wasps", Color("ffd070"), 0.85, {"rings": 2}],
	"wasp_nectar_cache": ["wsp_cup", "wasps", Color("ffd84a"), 0.85],
	"wasp_guard_comb": ["wsp_comb", "wasps", Color("ff7a1a"), 0.95, {"rings": 3, "horns": 4}],
	"wasp_raider_comb": ["wsp_comb", "wasps", Color("ffd040"), 0.9, {"rings": 2, "hang": true}],
	"wasp_hornet_loft": ["wsp_comb", "wasps", Color("ff8a20"), 0.95, {"rings": 2, "tiers": 3, "hang": true}],
	"wasp_sting_gallery": ["wsp_comb", "wasps", Color("ff5a2a"), 0.9, {"rings": 3, "tiers": 2, "rack": true}],
	"wasp_mud_kiln": ["wsp_kiln", "wasps", Color("ff9040"), 0.95],
	"wasp_royal_comb": ["wsp_comb", "wasps", Color("fff0a0"), 0.95, {"rings": 2, "tiers": 2, "sacs": 6}],
	"wasp_mutation_tower": ["wsp_spire", "wasps", Color("ffb020"), 1.0, {"h": 3.6, "head": true}],
	"wasp_paper_spire": ["wsp_spire", "wasps", Color("ffcf40"), 0.9, {"h": 4.4}],
	"wasp_nectar_hall": ["wsp_comb", "wasps", Color("9dff6a"), 0.85, {"rings": 3, "pool": true}],
	"wasp_hornet_throne": ["wsp_comb", "wasps", Color("ff3a1a"), 1.0, {"rings": 3, "tiers": 3, "sacs": 6, "horns": 4}],
	"wasp_paper_wall": ["wsp_wall", "wasps", Color(0, 0, 0, 0), 0.6],
	"wasp_sting_turret": ["wsp_turret", "wasps", Color("ff6a2a"), 0.72],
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
	# Rooted plant creeps and the mud and slime creatures (they never walk far).
	"creep_flytrap": ["sacs", "neutral", Color("ff4a3a"), 0.55],
	"creep_flytrap_behemoth": ["sacs", "neutral", Color("ff2a1a"), 1.1],
	"creep_pitcher_plant": ["cup", "neutral", Color("b6ff4a"), 0.6],
	"creep_sundew": ["cluster", "neutral", Color("ff6ab0"), 0.45],
	"creep_thorn_bush": ["thorn_wall", "neutral", Color("9dff6a"), 0.45],
	"creep_thorn_vine": ["thorn_wall", "neutral", Color("d23a6a"), 0.38],
	"creep_treant_stump": ["hollow_log", "neutral", Color("7aff9a"), 0.95],
	"creep_puffball": ["sacs", "neutral", Color("e8e0b0"), 0.3],
	"creep_mushroom_giant": ["cluster", "neutral", Color("ffb36a"), 0.85],
	"creep_mud_elemental": ["mound", "neutral", Color("c08a4a"), 0.8],
	"creep_bog_slime": ["boulder", "neutral", Color("6aff8a"), 0.4],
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
	"neutral_honey_pot": ["sacs", "neutral", Color("ffa020"), 0.8],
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
