## Headless smoke tests for the procedural models:
##   godot --headless --path client -s res://scripts/models/tests/run_model_tests.gd
## Exits 0 when every check passes. Catches the regressions that matter for
## the client contract: every data id builds, origin sits on the footprint,
## models face -Z, air flag, team recolour and animation stepping.
extends "model_tests_anim.gd"


func _init() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	_test_lazy_loading()
	_test_every_data_id_has_model()
	_test_models_sit_on_ground_and_face_forward()
	_test_air_flag()
	_test_team_recolour()
	_test_animation_steps()
	_test_feet_stay_planted()
	_test_buildings_distinct()
	_test_building_stages()
	_test_warm_up_caches_geometry()
	_test_primitive_winding()
	_test_units_distinct()
	_test_attack_animations_distinct()
	_test_attack_poses_read_from_afar()
	_test_lunge_peaks_on_hit_event()
	_test_worker_animations()
	_test_orientation_conventions()
	_test_tiers_and_mutations_visible()
	_test_team_plates_face_up()
	_test_library_returns_null_for_unknown()
	(load("res://scripts/models/tests/extra_model_tests.gd") as GDScript).call("run", _fails)
	if errors.count > 0:
		_fails.append("engine/script errors: %d, last: %s" % [errors.count, errors.last])
	for f in _fails:
		print("  FAIL  ", f)
	print("model tests: %s" % ("ok" if _fails.is_empty() else "%d failed" % _fails.size()))
	quit(0 if _fails.is_empty() else 1)


## Team armour must sit where the RTS camera looks: the plated surface
## (thorax, gaster or abdomen) shows a fair share of team paint from above.
func _test_team_plates_face_up() -> void:
	for id in ["ant_worker", "spider_spiderling", "bee_worker"]:
		var n := Registry.build(id, Color.RED)
		var mi := n.find_child("Mesh", true, false) as MeshInstance3D
		var best := 0.0
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var top := 0
			var painted := 0
			for i in nr.size():
				if nr[i].y > 0.5:
					top += 1
					if col[i].g < 0.35:
						painted += 1
			best = maxf(best, float(painted) / maxi(top, 1))
		_check(best > 0.08, "%s team plates barely visible from above (best %.0f%%)" % [id, best * 100.0])
		n.free()


## Every unit (and species variant) is its own model, not a recolour or a
## scaled copy. Compared at model scale 1, per body part (each material
## surface: thorax, head, gaster/abdomen, legs, armour...), two units count as
## near-identical when they have the same parts, every part's bounding box
## is within 6% on each axis AND the vertex counts are within 3%.
const SPECIES_VARIANTS := ["ant_worker@red_ants", "ant_worker@yellow_ants", "ant_soldier@red_ants",
	"ant_soldier@yellow_ants"]


func _test_units_distinct() -> void:
	var sigs := {}
	var ids: Array = Array(Registry.UNIT_IDS) + SPECIES_VARIANTS
	for entry: String in ids:
		var parts := entry.split("@")
		var n := Registry.build(parts[0], Color.RED, parts[1] if parts.size() > 1 else "")
		var mi := n.find_child("Mesh", true, false) as MeshInstance3D
		if mi == null:
			_fails.append("%s has no skinned mesh" % entry)
			n.free()
			continue
		var verts := 0
		for si in mi.mesh.get_surface_count():
			verts += (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var boxes := {}
		for si in mi.mesh.get_surface_count():
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var box := AABB(v[0], Vector3.ZERO)
			for p in v:
				box = box.expand(p)
			boxes[mi.mesh.surface_get_name(si)] = box.size
		sigs[entry] = {"parts": boxes, "verts": verts}
		n.free()
	var keys: Array = sigs.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a: Dictionary = sigs[keys[i]]
			var b: Dictionary = sigs[keys[j]]
			var same_parts: bool = (a.parts as Dictionary).keys() == (b.parts as Dictionary).keys()
			if same_parts:
				for part: String in a.parts:
					var sa: Vector3 = a.parts[part]
					var sb: Vector3 = b.parts[part]
					for axis in 3:
						if absf(sa[axis] - sb[axis]) > 0.06 * maxf(sa[axis], sb[axis]):
							same_parts = false
			var same_verts := absf(a.verts - b.verts) <= 0.03 * maxf(a.verts, b.verts)
			_check(not (same_parts and same_verts), "%s and %s are near-identical models (%d vs %d verts)" % [keys[i], keys[j],
					a.verts, b.verts])


func _test_library_returns_null_for_unknown() -> void:
	_check(Library.create("not_a_unit", Color.RED) == null, "library must return null for unknown ids")
	var n := Library.create("ant_worker", Color.RED)
	_check(n != null, "library must build known ids")
	if n:
		n.free()
