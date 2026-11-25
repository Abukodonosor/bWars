## Maps data ids (data/units, data/buildings, resource kinds) to procedural
## models. The single entry point for the client:
##   ModelRegistry.build("ant_soldier", team_color) -> Node3D
## Species variants come from the id prefix (red_*, yellow_*) or the optional
## `species` argument (a data/factions/species id such as "red_ants").
##
## Ids without a bespoke model reuse the closest one, scaled, so every id in
## data/ renders as an insect. Those reuses are listed in FALLBACK below.
extends RefCounted

const Insects := preload("res://scripts/models/insect_builder.gd")
const Structures := preload("res://scripts/models/structure_builder.gd")
const Flyers := preload("res://scripts/models/flyer_builder.gd")

## Bespoke models.
const UNITS := {
	"ant_worker": {"kind": "ant", "key": "ant_worker", "scale": 1.0},
	"ant_soldier": {"kind": "ant", "key": "ant_soldier", "scale": 1.3, "soldier": true,
		"head": Vector3(0.27, 0.21, 0.23), "mandible": 1.55, "gaster": Vector3(0.22, 0.19, 0.27)},
	"spider_spiderling": {"kind": "spider", "key": "spider_spiderling", "scale": 1.0},
	"spider_trapdoor": {"kind": "spider", "key": "spider_trapdoor", "scale": 1.4, "fighter": true,
		"abdomen": Vector3(0.3, 0.26, 0.36)},
	# Flyers ("air": true). PLACEHOLDER ids: Bees are not in v0 data. The data
	# owner expects bee_worker to stay but bee_fighter to be renamed after its
	# mutation, so do not wire these ids into anything that needs them fixed.
	"bee_worker": {"kind": "bee", "key": "bee_worker", "scale": 1.0, "air": true},
	"bee_fighter": {"kind": "bee", "key": "bee_fighter", "scale": 1.25, "fighter": true, "air": true},
}

## Other data ids: base model id plus overrides. Placeholders until they get
## their own models (rhino beetle and giant tarantula especially).
const FALLBACK := {
	"ant_broodling": ["ant_worker", {"scale": 0.7}],
	"ant_major": ["ant_soldier", {"scale": 1.65}],
	"ant_spitter": ["ant_worker", {"scale": 1.15, "gaster": Vector3(0.3, 0.27, 0.36),
		"gaster_glow": Color(0.55, 0.9, 0.2)}],
	"red_fire_spitter": ["ant_worker", {"scale": 1.15, "gaster": Vector3(0.3, 0.27, 0.36),
		"gaster_glow": Color(1.0, 0.45, 0.1)}],
	"yellow_runner": ["ant_worker", {"scale": 1.1}],
	"ant_rhino_beetle": ["ant_soldier", {"scale": 2.3}],
	"spider_hatchling": ["spider_spiderling", {"scale": 0.7}],
	"spider_weaver": ["spider_spiderling", {"scale": 1.25}],
	"spider_widow": ["spider_trapdoor", {"scale": 1.3, "abdomen": Vector3(0.36, 0.33, 0.42)}],
	"spider_giant_tarantula": ["spider_trapdoor", {"scale": 2.6}],
	# Healers (Agent K): placeholders on worker bodies until they get their own look.
	"ant_nurse": ["ant_worker", {"scale": 1.05, "gaster": Vector3(0.28, 0.25, 0.34),
		"gaster_glow": Color(0.45, 1.0, 0.55)}],
	"ant_jelly_carrier": ["ant_worker", {"scale": 1.15, "gaster": Vector3(0.32, 0.27, 0.38),
		"gaster_glow": Color(1.0, 0.85, 0.35)}],
	"spider_silk_healer": ["spider_spiderling", {"scale": 1.15}],
	"spider_cocoon_tender": ["spider_spiderling", {"scale": 1.35}],
	# Heroes: oversized versions until bespoke hero models exist.
	"hero_queen_ant": ["ant_soldier", {"scale": 1.9, "gaster": Vector3(0.3, 0.25, 0.4)}],
	"hero_matriarch_spider": ["spider_trapdoor", {"scale": 2.0, "abdomen": Vector3(0.36, 0.32, 0.42)}],
}

## Buildings: builder + size. Non-townhall buildings reuse the townhall look
## until they get their own models. Size 1.0 fills the default 2.0 footprint
## radius; placeholders stay near it (sim footprint must match) but a little
## smaller so the townhall still stands out. data/buildings is the source of
## truth for ids: the model test fails when one is missing here.
const BUILDINGS := {
	"ant_hive": ["ant", 1.0],
	"spider_nest": ["spider", 1.0],
	"ant_beetle_pen": ["ant", 0.9], "ant_caste_chamber": ["ant", 0.85],
	"ant_chitin_forge": ["ant", 0.9], "ant_royal_altar": ["ant", 0.85],
	"ant_venom_nest": ["ant", 0.85], "red_ember_nest": ["ant", 0.85],
	"yellow_tunnel_network": ["ant", 0.85], "yellow_tunnel_mouth": ["ant", 0.85],
	"ant_fungus_garden": ["ant", 0.85], "ant_feeder": ["ant", 0.85],
	"ant_evolution_tower": ["ant", 0.9],
	"spider_ambush_burrow": ["spider", 0.85], "spider_brood_throne": ["spider", 0.9],
	"spider_shrine": ["spider", 0.85], "spider_silk_loom": ["spider", 0.9],
	"spider_venom_den": ["spider", 0.85], "spider_cocoon_larder": ["spider", 0.85],
	"spider_feeder": ["spider", 0.85], "spider_evolution_tower": ["spider", 0.9],
	# Neutral map tunnel (radius 1.5): untinted, belongs to nobody.
	"neutral_burrow_entrance": ["neutral", 1.5],
}

## Resource nodes. Agent C's model factory asks for "<kind>_node".
const RESOURCES := {"food": "food", "food_node": "food", "minerals": "minerals",
	"minerals_node": "minerals", "mineral_crystal": "minerals"}

## Species implied by an id prefix.
const PREFIX_SPECIES := {"red_": "red_ants", "yellow_": "yellow_ants"}


static func build(unit_id: String, team_color: Color, species := "") -> Node3D:
	var node := try_build(unit_id, team_color, species)
	if node == null:
		push_warning("model_registry: no model for '%s', using placeholder" % unit_id)
		node = _placeholder(team_color)
	node.set_meta("model_id", unit_id)
	node.set_meta("air", is_air(unit_id))
	return node


## Like build() but returns null for unknown ids (for callers with their own
## fallback, such as the model factory).
static func try_build(unit_id: String, team_color: Color, species := "") -> Node3D:
	if RESOURCES.has(unit_id):
		return Structures.food_node() if RESOURCES[unit_id] == "food" else Structures.minerals_node()
	if BUILDINGS.has(unit_id):
		var b: Array = BUILDINGS[unit_id]
		match b[0]:
			"ant": return Structures.ant_hive(team_color, b[1])
			"spider": return Structures.spider_nest(team_color, b[1])
			"neutral": return Structures.burrow(b[1])
		return null
	var spec := unit_spec(unit_id, species)
	if spec.is_empty():
		return null
	match spec.kind:
		"ant": return Insects.ant(spec, team_color)
		"spider": return Insects.spider(spec, team_color)
		"bee": return Flyers.bee(spec, team_color)
	return null


## Resolved spec for a unit id ({} when unknown). Public for tests/gallery.
static func unit_spec(unit_id: String, species := "") -> Dictionary:
	var spec: Dictionary
	if UNITS.has(unit_id):
		spec = UNITS[unit_id].duplicate()
	elif FALLBACK.has(unit_id):
		spec = UNITS[FALLBACK[unit_id][0]].duplicate()
		spec.merge(FALLBACK[unit_id][1], true)
		spec.key = unit_id
	else:
		return {}
	if species == "":
		for prefix: String in PREFIX_SPECIES:
			if unit_id.begins_with(prefix):
				species = PREFIX_SPECIES[prefix]
	if species != "":
		spec.species = species
		spec.key = "%s_%s" % [spec.key, species]
	return spec


## True for flying models. Data (unit.movement) is the authoritative air flag
## for sim and editor; this only says how the model is built. Their body hovers above the origin (which stays on
## the ground), so the client can pick air layers, selection rings and health
## bar offsets. Built nodes also carry meta "air" = true.
static func is_air(unit_id: String) -> bool:
	return bool(unit_spec(unit_id).get("air", false))


static func has_model(unit_id: String) -> bool:
	return UNITS.has(unit_id) or FALLBACK.has(unit_id) or BUILDINGS.has(unit_id) \
			or RESOURCES.has(unit_id)


## Every id this registry answers for (gallery, tests).
static func all_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for d in [UNITS, FALLBACK, BUILDINGS, RESOURCES]:
		for k: String in d:
			out.append(k)
	return out


static func _placeholder(team_color: Color) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.0
	mi.mesh = cap
	mi.position.y = 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = team_color
	mi.material_override = m
	root.add_child(mi)
	return root
