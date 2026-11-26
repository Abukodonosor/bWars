## Checks for the second modeler's ids (model_registry_extra.gd), called
## from run_model_tests.gd. Kept in its own file so both modelers can add
## tests without editing the same lines.
##   - every extra id (and every id known from the feature branches' data,
##     BRANCH_IDS) builds a real model through the registry, one script per id
##   - bounds sanity: on the ground, centred, a plausible size
##   - forward axis: the Head bone (or Head node) sits ahead (-Z) of the
##     body on the centre line; legs come in mirrored left/right pairs
##   - distinctness: no two ids (master's or ours) with near-identical bounds
##     and vertex counts
##   - lazy build time: first build under a budget, cached rebuilds cheap
##   - every unit names an attack animation that exists; flyers are air
extends RefCounted

const Registry := preload("res://scripts/models/model_registry.gd")
const Extra := preload("res://scripts/models/model_registry_extra.gd")

## Ids found in data on the feature branches (docs/MODELS.md lists the
## source of each); every one must have a model once it is listed here.
const BRANCH_IDS := [
	# feat/centipede-faction
	"centipede_grub", "centipede_redhead", "centipede_venom_spitter", "centipede_scutigera", "centipede_lithobius",
	"centipede_bloat_millipede", "centipede_velvet_worm", "centipede_armored_millipede", "centipede_spore_mortar",
	"centipede_brood_carrier", "centipede_symbiote_medic", "centipede_lacewing", "centipede_leviathan", "centipede_segmentling",
	"centipede_slime_pool", "centipede_venom_pool", "centipede_spore_mine", "hero_centipede_warlord",
	"centipede_hollow", "centipede_house", "centipede_feeder", "centipede_molting_pit", "centipede_venom_cistern",
	"centipede_altar", "centipede_spore_pod", "centipede_upgrade_spire", "centipede_burrow_tunnel",
	"centipede_slime_grotto", "centipede_millipede_den", "centipede_deep_nest",
]

## First build of a model (script load + geometry) and an instance from the
## cached template, in ms. Generous: CI machines are slower than ours.
const COLD_BUDGET_MS := 6000.0
const WARM_BUDGET_MS := 40.0


static func run(fails: Array[String]) -> void:
	_ids_build(fails)
	_bounds_and_forward(fails)
	_distinct(fails)
	_anims_and_air(fails)


static func _check(fails: Array[String], cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


static func _script_path(id: String) -> String:
	if Extra.BUILDINGS.has(id):
		return Extra.BUILDING_DIR % id
	return Extra.UNIT_DIR % id


static func _ids_build(fails: Array[String]) -> void:
	for id: String in BRANCH_IDS:
		_check(fails, Registry.has_model(id), "branch id %s has no model" % id)
	var scripts := {}
	for id in Extra.all_ids():
		_check(fails, not Registry.UNIT_IDS.has(id) and not Registry.BUILDINGS.has(id), "%s is in both registries" % id)
		var path := _script_path(id)
		_check(fails, ResourceLoader.exists(path), "%s has no model script %s" % [id, path])
		_check(fails, not scripts.has(path), "%s and %s share %s" % [id, scripts.get(path, ""), path])
		scripts[path] = id
		var t := Time.get_ticks_usec()
		var n := Registry.try_build(id, Color.RED)
		var cold := (Time.get_ticks_usec() - t) / 1000.0
		_check(fails, n != null, "%s did not build" % id)
		if n == null:
			continue
		_check(fails, n.has_method("set_team_color"), "%s lacks set_team_color" % id)
		n.free()
		t = Time.get_ticks_usec()
		n = Registry.try_build(id, Color.BLUE)
		var warm := (Time.get_ticks_usec() - t) / 1000.0
		n.free()
		_check(fails, cold < COLD_BUDGET_MS, "%s first build %.0f ms (budget %.0f)" % [id, cold, COLD_BUDGET_MS])
		_check(fails, warm < WARM_BUDGET_MS, "%s cached build %.1f ms (budget %.0f)" % [id, warm, WARM_BUDGET_MS])


static func _bounds_and_forward(fails: Array[String]) -> void:
	for id in Extra.all_ids():
		var n := Registry.build(id, Color.RED)
		var box := aabb(n, Transform3D.IDENTITY)
		_check(fails, box.position.y > -0.1, "%s dips below ground (min y %.2f)" % [id, box.position.y])
		_check(fails, absf(box.get_center().x) < 0.35 * maxf(box.size.x, 1.0), "%s not centred (x %.2f)" % [id, box.get_center().x])
		_check(fails, box.size.length() > 0.3 and box.size.length() < 30.0, "%s implausible size %s" % [id, box.size])
		if Extra.UNIT_IDS.has(id):
			var skel := n.find_child("Skeleton", true, false) as Skeleton3D
			_check(fails, skel != null and skel.find_bone("Head") >= 0, "%s has no Head bone" % id)
			if skel != null and skel.find_bone("Head") >= 0:
				var hp := skel.get_bone_global_rest(skel.find_bone("Head")).origin
				var bp := skel.get_bone_global_rest(skel.find_bone("Body")).origin
				_check(fails, hp.z < bp.z - 0.05, "%s head not ahead (-Z) of the body" % id)
				_check(fails, absf(hp.x) < 0.02, "%s head off the centre line" % id)
			var legs: Array = n.get("legs")
			for leg in legs:
				var twin = null
				for o in legs:
					if o.pair == leg.pair and o.side == -leg.side:
						twin = o
				_check(fails, twin != null and absf(leg.rest_foot.x + twin.rest_foot.x) < 0.01, "%s legs not mirrored (pair %d)" % [id, leg.pair])
				_check(fails, signf(leg.rest_foot.x) == signf(leg.side), "%s leg on the wrong side (pair %d)" % [id, leg.pair])
			# The rig must step without errors for a while.
			n.set("auto_speed", false)
			n.set("move_speed", 0.6)
			for k in 10:
				n.call("_pose", 1.0 / 30.0)
		n.free()


## Overall bounds + vertex count per id; two ids within 3% on every axis
## and in vertex count are the same model in disguise.
static func _distinct(fails: Array[String]) -> void:
	var sigs := {}
	var ids := PackedStringArray(Registry.UNIT_IDS)
	ids.append_array(Extra.all_ids())
	for id in ids:
		var n := Registry.build(id, Color.RED)
		var verts := 0
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).mesh
			if m == null:
				continue
			for s in m.get_surface_count():
				verts += (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		sigs[id] = [aabb(n, Transform3D.IDENTITY).size, verts]
		n.free()
	var keys: Array = sigs.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			if not (Extra.has_model(keys[i]) or Extra.has_model(keys[j])):
				continue
			var a: Vector3 = sigs[keys[i]][0]
			var b: Vector3 = sigs[keys[j]][0]
			var same := absf(sigs[keys[i]][1] - sigs[keys[j]][1]) <= 0.03 * maxf(sigs[keys[i]][1], sigs[keys[j]][1])
			for axis in 3:
				if absf(a[axis] - b[axis]) > 0.03 * maxf(a[axis], b[axis]):
					same = false
			_check(fails, not same, "%s and %s are near-identical (%s vs %s)" % [keys[i], keys[j], a, b])


static func _anims_and_air(fails: Array[String]) -> void:
	var anims: Dictionary = (load("res://scripts/models/attack_anims.gd") as GDScript).get("ANIMS")
	for id: String in Extra.UNIT_IDS:
		var spec := Registry.unit_spec(id)
		_check(fails, anims.has(str(spec.get("attack_anim", ""))), "%s names no existing attack animation" % id)
		if bool(spec.get("air", false)):
			var n := Registry.build(id, Color.RED)
			_check(fails, Registry.is_air(id) and bool(n.get("flying")) and n.get_meta("air", false), "%s is not built as a flyer" % id)
			n.free()


static func aabb(n: Node, xf: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	var x := xf * (n as Node3D).transform if n is Node3D else xf
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		box = x * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var cb := aabb(c, x)
		if cb.size != Vector3.ZERO:
			box = cb if first else box.merge(cb)
			first = false
	return box
