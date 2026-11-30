## Maps data ids (data/units, data/buildings, resource kinds) to procedural
## models. The single entry point for the client:
##   ModelRegistry.build("ant_soldier", team_color) -> Node3D
## Species variants come from the id prefix (red_*, yellow_*) or the optional
## `species` argument (a data/factions/species id such as "red_ants").
##
## One script per model: units/<id>.gd (SPEC + build) and
## buildings/<id>.gd (build). Nothing is preloaded: a model's script, and the
## shared anatomy/building kits it uses, load on its first build and stay
## cached, so a match only loads the models of the factions actually in it.
## Geometry is cached per shape inside the builders.
extends RefCounted

const UNIT_DIR := "res://scripts/models/units/%s.gd"
const BUILDING_DIR := "res://scripts/models/buildings/%s.gd"

## Unit ids with a model script. Each has its own body-plan spec on a shared
## anatomy (ant, spider, beetle, bee, leech); see each script's comment.
const UNIT_IDS: Array[String] = [
	"ant_worker", "ant_broodling", "ant_soldier", "ant_major", "ant_spitter", "red_fire_spitter", "yellow_runner",
	"ant_rhino_beetle", "hero_queen_ant",
	# Siege catapults (Agent Q's roster, feat/unit-roster): model ids ahead of
	# the data merge.
	"ant_bombardier_beetle", "spider_silk_slinger",
	"spider_spiderling", "spider_hatchling", "spider_weaver", "spider_widow", "spider_trapdoor",
	"spider_giant_tarantula", "hero_matriarch_spider",
	# Healers (Agent K): single-target and area healers of both factions.
	"ant_nurse", "ant_jelly_carrier", "spider_silk_healer", "spider_cocoon_tender",
	# Hero evolution forms (levels 5 and 10, Agent K's hero system). Model ids
	# only until data defines them.
	"hero_queen_ant_hybrid", "hero_queen_ant_apex", "hero_matriarch_spider_hybrid", "hero_matriarch_spider_apex",
	# PLACEHOLDER ids, not in data yet: an elite ant, bees (bee_fighter may be
	# renamed after its mutation), and future bee and leech heroes.
	"ant_bullet_elite", "bee_worker", "bee_fighter", "hero_bee_queen", "hero_leech_lord",
]

## Building id -> model size (1.0 fills the default 2.0 footprint radius;
## the sim footprint must match). data/buildings is the source of truth for
## ids: the model test fails when one is missing here.
const BUILDINGS := {
	# Ants (docs/BUILDINGS.md: earth, resin, armour).
	"ant_hive": 1.0, "ant_house": 0.9, "ant_feeder": 0.85, "ant_chitin_forge": 0.9, "ant_venom_nest": 0.85,
	"red_ember_nest": 0.85, "ant_royal_altar": 0.9, "ant_spitter_mound": 0.72, "ant_upgrade_spire": 0.9,
	"ant_tunnel_entrance": 0.75, "ant_caste_chamber": 0.9, "yellow_tunnel_network": 0.95, "yellow_tunnel_mouth": 0.75,
	"ant_beetle_pen": 1.0,
	# Spiders (silk, stone, bone).
	"spider_nest": 1.0, "spider_house": 0.9, "spider_silk_loom": 0.9,
	"spider_ambush_burrow": 0.85, "spider_shrine": 0.9, "spider_web_trap": 0.5, "spider_upgrade_spire": 0.9,
	"spider_silk_tunnel": 0.75, "spider_venom_den": 0.9, "spider_brood_throne": 1.0,
	# Food drop-offs of the newer races (low, wide, buildings/food_kit.gd).
	"spider_web_larder": 0.85, "termite_fungus_farm": 0.85, "wasp_nectar_cache": 0.85, "parasite_blood_pool": 0.85,
	# Neutral map tunnel: the value is its footprint radius, not a scale.
	"neutral_burrow_entrance": 1.5,
	# PLACEHOLDER: bees have no buildings in data yet; shows the wax language.
	"bee_hive": 1.0,
}

## Main bases at tier 2 (in-place upgrade): the tier 1 model, a size larger.
const UPGRADED_BASES := {"ant_great_mound": "ant_hive", "spider_high_citadel": "spider_nest",
	"centipede_deep_hollow": "centipede_hollow", "wasp_paper_palace": "wasp_paper_nest",
	"parasite_host_colony": "parasite_host_mound"}

## Resource nodes. The model factory asks for "<kind>_node".
const RESOURCES := {"food": "food_node", "food_node": "food_node", "minerals": "minerals_node",
	"minerals_node": "minerals_node", "mineral_crystal": "minerals_node"}

## Species implied by an id prefix.
const PREFIX_SPECIES := {"red_": "red_ants", "yellow_": "yellow_ants"}

## Ids modelled by the second modeler (Agent AD) live in their own list so
## both modelers append without touching each other's entries.
const Extra := preload("res://scripts/models/model_registry_extra.gd")
## Termite race (docs/TERMITES.md): one spec table, no per-id scripts.
const Termites := preload("res://scripts/models/model_registry_termites.gd")
## Centipedes, wasps and shared-pool heroes (docs/CENTIPEDES.md, docs/WASPS.md).
const Races := preload("res://scripts/models/model_registry_races.gd")
## Parasite brood (docs/PARASITES.md): one spec table, no per-id scripts.
const Parasites := preload("res://scripts/models/model_registry_parasites.gd")
## Body role parts (acid/heal/fire/oil/mud sacs, tank heads) per unit id.
const Roles := preload("res://scripts/models/alien_roles.gd")

static var _scripts: Dictionary = {}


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
	if UPGRADED_BASES.has(unit_id):
		var base := try_build(UPGRADED_BASES[unit_id], team_color, species)
		if base != null:
			base.scale *= 1.12
			_add_tier_crest(base)
		return base
	if RESOURCES.has(unit_id):
		return _script(BUILDING_DIR % RESOURCES[unit_id]).call("build", Color.WHITE, 1.0)
	if Extra.is_static(unit_id):
		return Extra.build_static(unit_id, team_color, species)
	if Termites.is_static(unit_id):
		return Termites.build_static(unit_id, team_color)
	if Races.is_static(unit_id):
		return Races.build_static(unit_id, team_color)
	if Parasites.is_static(unit_id):
		return Parasites.build_static(unit_id, team_color)
	if BUILDINGS.has(unit_id):
		# Species material language (red: scorched clay and embers, yellow:
		# ochre and sulphur) comes from the id prefix or the owner's species.
		var sp := species if species != "" else _prefix_species(unit_id)
		_script(BUILDING_DIR % "building_kit").call("use_species", sp)
		var node: Node3D = _script(BUILDING_DIR % unit_id).call("build", team_color, float(BUILDINGS[unit_id]))
		_script(BUILDING_DIR % "building_kit").call("use_species", "")
		return node
	if _proc_has(unit_id):
		var proc: Node3D = _script(BUILDING_DIR % "procedural_building").call("build", unit_id, team_color, species)
		if unit_id.begins_with("creep_") and proc != null:
			# Building shapes sit sunk into the ground; a plant creep stands on it.
			var lift := -minf(_bounds(proc).position.y, 0.0)
			for c in proc.get_children():
				if c is Node3D:
					(c as Node3D).position.y += lift
		return proc
	var spec := unit_spec(unit_id, species)
	if spec.is_empty():
		return null
	if Termites.has_model(unit_id):
		return Termites.build_unit(unit_id, spec, team_color)
	if Races.has_model(unit_id):
		return Races.build_unit(unit_id, spec, team_color)
	if Parasites.has_model(unit_id):
		return Parasites.build_unit(unit_id, spec, team_color)
	return _script(UNIT_DIR % unit_id).call("build", spec, team_color)


## Resolved spec for a unit id ({} when unknown). Public for tests/gallery.
static func unit_spec(unit_id: String, species := "") -> Dictionary:
	var spec: Dictionary = Termites.spec(unit_id)
	if spec.is_empty():
		spec = Races.spec(unit_id)
	if spec.is_empty():
		spec = Parasites.spec(unit_id)
	if spec.is_empty():
		if not UNIT_IDS.has(unit_id) and not Extra.UNIT_IDS.has(unit_id):
			return {}
		spec = (_script(UNIT_DIR % unit_id).get("SPEC") as Dictionary).duplicate()
	spec.merge(Roles.for_id(unit_id), false)
	if species == "":
		for prefix: String in PREFIX_SPECIES:
			if unit_id.begins_with(prefix):
				species = PREFIX_SPECIES[prefix]
	if species != "":
		spec.species = species
		spec.key = "%s_%s" % [spec.key, species]
	return spec


## True for flying models. Data (unit.movement) is the authoritative air flag
## for sim and editor; this only says how the model is built. Their body
## hovers above the origin (which stays on the ground), so the client can
## pick air layers, selection rings and health bar offsets. Built nodes also
## carry meta "air" = true.
static func is_air(unit_id: String) -> bool:
	return bool(unit_spec(unit_id).get("air", false))


static func has_model(unit_id: String) -> bool:
	return UNIT_IDS.has(unit_id) or BUILDINGS.has(unit_id) or RESOURCES.has(unit_id) or UPGRADED_BASES.has(unit_id) \
			or Extra.has_model(unit_id) \
			or Termites.has_model(unit_id) or Races.has_model(unit_id) or Parasites.has_model(unit_id) \
			or _proc_has(unit_id)


## Every id this registry answers for (gallery, tests).
static func all_ids() -> PackedStringArray:
	var out := PackedStringArray(UNIT_IDS)
	for d in [BUILDINGS, RESOURCES, UPGRADED_BASES]:
		for k: String in d:
			out.append(k)
	out.append_array(Extra.all_ids())
	out.append_array(Termites.all_ids())
	out.append_array(Races.all_ids())
	out.append_array(Parasites.all_ids())
	for k: String in (_script(BUILDING_DIR % "procedural_specs").get("SPECS") as Dictionary):
		out.append(k)
	return out


## Building ids without a hand-made script get a procedural model from a
## spec row (buildings/procedural_specs.gd) instead of the placeholder.
static func _proc_has(id: String) -> bool:
	return bool(_script(BUILDING_DIR % "procedural_specs").call("has", id))


## Builds and discards one model so its script and geometry are cached:
## call ahead of time (spread over frames) to avoid a hitch on first spawn.
static func warm_up(unit_id: String, species := "") -> void:
	var n := try_build(unit_id, Color.WHITE, species)
	if n != null:
		n.free()


static func _prefix_species(id: String) -> String:
	for prefix: String in PREFIX_SPECIES:
		if id.begins_with(prefix):
			return PREFIX_SPECIES[prefix]
	return ""


## Which scripts have been loaded so far (tests: lazy loading).
static func loaded_scripts() -> PackedStringArray:
	return PackedStringArray(_scripts.keys())


static func _script(path: String) -> GDScript:
	if not _scripts.has(path):
		_scripts[path] = load(path)
	return _scripts[path]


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


## Tier 2 main bases: a gold ring and a glowing tip on top of the tier 1 model.
static func _add_tier_crest(base: Node3D) -> void:
	# On the finished body (construction stages show and hide it).
	var holder: Node3D = base.find_child("Body", false, false) as Node3D
	if holder == null:
		holder = base
	var top := _bounds(holder).end.y
	var ring := MeshInstance3D.new()
	ring.name = "TierCrest"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.55
	ring.mesh = torus
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.65, 0.25)
	gold.metallic = 0.9
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.75, 0.3) * 0.4
	ring.material_override = gold
	ring.position.y = top + 0.15
	holder.add_child(ring)
	var tip := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.16
	orb.height = 0.32
	tip.mesh = orb
	tip.material_override = gold
	tip.position.y = top + 0.45
	holder.add_child(tip)


## Merged mesh bounds of a model in its own space (unscaled children).
static func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[n, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var box := xf * (node as MeshInstance3D).get_aabb()
			out = box if first else out.merge(box)
			first = false
		for c in node.get_children():
			if c is Node3D:
				stack.append([c, xf * (c as Node3D).transform])
	return out
