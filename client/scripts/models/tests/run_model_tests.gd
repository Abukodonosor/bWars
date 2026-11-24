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
	_test_every_data_id_has_model()
	_test_models_sit_on_ground_and_face_forward()
	_test_air_flag()
	_test_team_recolour()
	_test_animation_steps()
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
		var m := (mi as MeshInstance3D).material_override as ShaderMaterial
		if m and float(m.get_shader_parameter("team_mix")) > 0.5:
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
		var leg := n.find_child("Leg", true, false) as Node3D
		var before := leg.basis
		n.set("move_speed", 1.5)
		for i in 30:
			n.call("_pose", 1.0 / 60.0)
		_check(not leg.basis.is_equal_approx(before), "%s legs did not move" % id)
		n.call("strike")
		n.call("_pose", 0.1)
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
