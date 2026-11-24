## Headless smoke tests for the procedural models:
##   godot --headless --path client -s res://scripts/models/tests/run_model_tests.gd
## Exits 0 when every check passes. Catches the regressions that matter for
## the client contract: every data id builds, origin sits on the footprint,
## models face -Z, air flag, team recolour and animation stepping.
extends SceneTree

const Registry := preload("res://scripts/models/model_registry.gd")
const Library := preload("res://scripts/models/model_library.gd")

## Override with MODEL_TEST_DATA=/path/to/data to check another branch's data
## (e.g. the data owner's worktree) without copying it here.
const DATA_SUBDIRS := ["units", "buildings", "heroes"]

var _fails: Array[String] = []


class ErrorCounter extends Logger:
	var count := 0
	var last := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s (%s:%d in %s)" % [rationale if rationale else code, file, line, function]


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
	_test_library_returns_null_for_unknown()
	if errors.count > 0:
		_fails.append("engine/script errors: %d, last: %s" % [errors.count, errors.last])
	for f in _fails:
		print("  FAIL  ", f)
	print("model tests: %s" % ("ok" if _fails.is_empty() else "%d failed" % _fails.size()))
	quit(0 if _fails.is_empty() else 1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


## Must run first: building one ant loads only that model's script.
func _test_lazy_loading() -> void:
	_check(Registry.loaded_scripts().is_empty(), "registry preloaded scripts: %s" % Registry.loaded_scripts())
	var n := Registry.build("ant_worker", Color.RED)
	n.free()
	var loaded := Registry.loaded_scripts()
	_check(loaded.size() == 1 and loaded[0].ends_with("units/ant_worker.gd"), "ant_worker loaded more: %s" % loaded)
	for path in loaded:
		_check(not path.contains("spider") and not path.contains("bee"), "ant build loaded %s" % path)


func _test_every_data_id_has_model() -> void:
	var root := OS.get_environment("MODEL_TEST_DATA")
	if root == "":
		root = ProjectSettings.globalize_path("res://../data")
	for sub in DATA_SUBDIRS:
		for path in _json_files(root.path_join(sub)):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and d.has("id"):
				_check(Registry.has_model(d.id), "no model for data id %s" % d.id)
	for id in ["food_node", "minerals_node"]:
		_check(Registry.has_model(id), "no model for resource %s" % id)


func _test_models_sit_on_ground_and_face_forward() -> void:
	for id in Registry.all_ids():
		var n := Registry.build(id, Color.RED)
		var box := _aabb(n, Transform3D.IDENTITY)
		_check(box.position.y > -0.1, "%s dips below ground (min y %.2f)" % [id, box.position.y])
		_check(absf(box.get_center().x) < 0.35 * maxf(box.size.x, 1.0),
				"%s not centred on origin (x %.2f)" % [id, box.get_center().x])
		var head := n.find_child("Head", true, false) as Node3D
		if head:
			_check(_local_pos(n, head).z < 0.0, "%s head not toward -Z" % id)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		if skel and skel.find_bone("Head") >= 0:
			_check(skel.get_bone_global_rest(skel.find_bone("Head")).origin.z < 0.0, "%s head not toward -Z" % id)
		n.free()


func _test_air_flag() -> void:
	_check(Registry.is_air("bee_worker") and Registry.is_air("bee_fighter"), "bees must be air")
	_check(not Registry.is_air("ant_worker"), "ants are ground units")
	var bee := Registry.build("bee_worker", Color.BLUE)
	_check(bee.get_meta("air", false), "bee node lacks air meta")
	# Client owns flight height and the shadow: the model sits on its origin.
	_check(bee.find_child("ShadowBlob", true, false) == null, "flyer must not bake a shadow")
	for t in 20:
		bee.call("_pose", 0.13)
		var box := _aabb(bee, Transform3D.IDENTITY)
		_check(box.position.y > -0.02, "flyer dips below origin while hovering (%.2f)" % box.position.y)
		_check(box.position.y < 0.25, "flyer floats above its origin (%.2f)" % box.position.y)
	bee.free()


func _test_team_recolour() -> void:
	var n := Registry.build("ant_soldier", Color.RED)
	_check(n.has_method("set_team_color"), "unit lacks set_team_color")
	n.set_team_color(Color.GREEN)
	var found := false
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var mats: Array = [inst.material_override]
		for s in inst.mesh.get_surface_count():
			mats.append(inst.get_surface_override_material(s))
		for mat in mats:
			var m := mat as ShaderMaterial
			var pm: Dictionary = m.get_meta("params", {}) if m else {}
			if float(pm.get("team_mix", 0.0)) > 0.5 or float(pm.get("team_plate_mix", 0.0)) > 0.5:
				found = true
				_check(m.get_shader_parameter("team_color") == Color.GREEN, "team part not recoloured")
	_check(found, "soldier has no team-coloured parts")
	n.free()
	var hive := Registry.build("ant_hive", Color.RED)
	_check(hive.has_method("set_team_color"), "building lacks set_team_color")
	hive.free()


func _test_animation_steps() -> void:
	for id in ["ant_worker", "spider_trapdoor", "bee_fighter"]:
		var n := Registry.build(id, Color.RED)
		n.set("auto_speed", false)
		var skel := n.find_child("Skeleton", true, false) as Skeleton3D
		_check(skel != null, "%s has no skeleton" % id)
		if skel == null:
			n.free()
			continue
		var femur := skel.find_bone("Femur")
		var before := skel.get_bone_pose(femur)
		n.set("move_speed", 1.5)
		for i in 30:
			n.call("_pose", 1.0 / 60.0)
		_check(not skel.get_bone_pose(femur).is_equal_approx(before), "%s legs did not move" % id)
		for kind in ["melee", "ranged"]:
			n.call("set_windup", 1.0, kind)
			n.call("_pose", 0.3)
			n.call("strike", kind)
			n.call("_pose", 0.1)
		n.call("hit", Vector3.RIGHT, 1.0)
		n.call("_pose", 0.1)
		var t: float = n.call("die")
		_check(t > 0.5 and t < 6.0, "%s death time %.2f" % [id, t])
		for i in 40:
			n.call("_pose", 0.1)
		n.free()


## Planted feet: walking on the treadmill, a foot in stance must move with
## the ground (backwards at walk speed), never skate forward.
func _test_feet_stay_planted() -> void:
	var n := Registry.build("ant_worker", Color.RED)
	n.set("auto_speed", false)
	n.set("move_speed", 0.6)
	for i in 20:
		n.call("_pose", 1.0 / 60.0)
	var legs: Array = n.get("legs")
	for leg in legs:
		if leg.swinging:
			continue
		var before: Vector3 = leg.foot
		n.call("_pose", 1.0 / 60.0)
		if not leg.swinging:
			var dz: float = leg.foot.z - before.z
			_check(absf(dz - 0.6 / 60.0) < 0.002, "stance foot slid (dz %.4f)" % dz)
			_check(absf(leg.foot.y) < 0.01, "stance foot off the ground (y %.3f)" % leg.foot.y)
		break
	# Stopping settles every foot onto the ground.
	n.set("move_speed", 0.0)
	for i in 90:
		n.call("_pose", 1.0 / 60.0)
	for leg in legs:
		_check(absf(leg.foot.y) < 0.01, "foot left in the air after stopping (y %.3f)" % leg.foot.y)
	n.free()


## Every building type has its own silhouette: no two share the same
## bounding box shape (size rounded to 5 cm).
func _test_buildings_distinct() -> void:
	var seen := {}
	for id: String in Registry.BUILDINGS:
		var n := Registry.build(id, Color.RED)
		var box := _aabb(n, Transform3D.IDENTITY)
		var key := "%d_%d_%d" % [roundi(box.size.x * 20), roundi(box.size.y * 20), roundi(box.size.z * 20)]
		_check(not seen.has(key), "%s has the same silhouette box as %s" % [id, seen.get(key, "")])
		seen[key] = id
		n.free()


func _test_building_stages() -> void:
	for id in ["ant_hive", "spider_nest", "ant_chitin_forge", "bee_hive"]:
		var n := Registry.build(id, Color.RED)
		_check(n.has_method("set_construction") and n.has_method("set_damage"), "%s lacks stage API" % id)
		var scaffold := n.find_child("Scaffold", false, false) as Node3D
		var body := n.find_child("Body", false, false) as Node3D
		_check(scaffold != null and scaffold.get_child_count() > 0, "%s has no scaffold" % id)
		n.call("set_construction", 0.1)
		_check(scaffold.visible and body.scale.y < 0.3, "%s scaffold stage wrong" % id)
		n.call("set_construction", 1.0)
		_check(not scaffold.visible and is_equal_approx(body.scale.y, 1.0), "%s not finished at 1.0" % id)
		n.call("set_damage", 0.8)
		_check(is_equal_approx(n.call("damage"), 0.8), "%s damage not stored" % id)
		n.free()


func _test_library_returns_null_for_unknown() -> void:
	_check(Library.create("not_a_unit", Color.RED) == null, "library must return null for unknown ids")
	var n := Library.create("ant_worker", Color.RED)
	_check(n != null, "library must build known ids")
	if n:
		n.free()


static func _aabb(n: Node, xf: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	for c in n.get_children():
		if not (c is Node3D):
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh and c.name != "ShadowBlob":
			var b := cx * (c as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var sub := _aabb(c, cx)
		if sub.size != Vector3.ZERO:
			box = sub if first else box.merge(sub)
			first = false
	return box


static func _local_pos(root: Node3D, n: Node3D) -> Vector3:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != root and cur != null:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf.origin


static func _json_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_json_files(dir.path_join(sub)))
	return out
