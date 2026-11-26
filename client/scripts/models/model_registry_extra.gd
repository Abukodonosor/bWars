## Second modeler's id list (Agent AD, branch feat/models-extra), loaded by
## model_registry.gd. Same layout as the main registry: one script per id,
## units/<id>.gd (SPEC + build) and buildings/<id>.gd (build); nothing is
## preloaded, a script loads on its first build. Ids are appended per
## faction block so parallel work merges line by line.
##
## Three kinds of entry:
##   UNIT_IDS   rigged units (insect_rig.gd): the registry's unit path
##   BUILDINGS  id -> size, built like the main registry's buildings
##   STATICS    unit-data ids that are props, not creatures (ground
##              effects, mines, destructible obstacles): units/<id>.gd with
##              build(team, size) returning a prop_anim.gd root
## See docs/MODELS.md for what is done and what is still a placeholder.
extends RefCounted

const UNIT_DIR := "res://scripts/models/units/%s.gd"
const BUILDING_DIR := "res://scripts/models/buildings/%s.gd"

const UNIT_IDS: Array[String] = [
	# Centipede Swarm (docs/CENTIPEDES.md on feat/centipede-faction).
	"centipede_grub", "centipede_redhead", "centipede_venom_spitter", "centipede_scutigera", "centipede_lithobius",
	"centipede_bloat_millipede", "centipede_velvet_worm", "centipede_armored_millipede", "centipede_spore_mortar",
	"centipede_brood_carrier", "centipede_symbiote_medic", "centipede_lacewing", "centipede_leviathan",
	"centipede_segmentling",
	"hero_centipede_warlord", "hero_centipede_warlord_hybrid", "hero_centipede_warlord_apex",
]

const BUILDINGS := {
	# Centipede Swarm: chitin rings, rot and fungus; long, low, curved.
	"centipede_hollow": 1.0, "centipede_house": 0.85, "centipede_feeder": 0.85, "centipede_molting_pit": 0.9,
	"centipede_venom_cistern": 0.85, "centipede_altar": 0.9, "centipede_spore_pod": 0.6, "centipede_upgrade_spire": 0.9,
	"centipede_burrow_tunnel": 0.75, "centipede_slime_grotto": 0.9, "centipede_millipede_den": 0.95,
	"centipede_deep_nest": 1.0,
}

const STATICS := {
	# Centipede ground effects (velvet worm fluids and the spore mine).
	"centipede_slime_pool": 1.0, "centipede_venom_pool": 1.0, "centipede_spore_mine": 1.0,
}


static func has_model(id: String) -> bool:
	return UNIT_IDS.has(id) or BUILDINGS.has(id) or STATICS.has(id)


## Buildings and statics: everything this list builds without a unit SPEC.
static func is_static(id: String) -> bool:
	return BUILDINGS.has(id) or STATICS.has(id)


static func build_static(id: String, team: Color, _species := "") -> Node3D:
	if BUILDINGS.has(id):
		return (load(BUILDING_DIR % id) as GDScript).call("build", team, float(BUILDINGS[id]))
	return (load(UNIT_DIR % id) as GDScript).call("build", team, float(STATICS[id]))


static func all_ids() -> PackedStringArray:
	var out := PackedStringArray(UNIT_IDS)
	for d in [BUILDINGS, STATICS]:
		for k: String in d:
			out.append(k)
	return out
