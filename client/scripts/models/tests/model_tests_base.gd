## Shared state and mesh/data helpers of the model smoke tests
## (run_model_tests.gd, through model_tests_build.gd and model_tests_anim.gd).
## Split from run_model_tests.gd to keep each file under the line limit.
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


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


## Ids of every data/<kind> json (recursive).
func _data_ids(kind: String) -> PackedStringArray:
	var root := OS.get_environment("MODEL_TEST_DATA")
	if root == "":
		root = ProjectSettings.globalize_path("res://../data")
	var out := PackedStringArray()
	for path in _json_files(root.path_join(kind)):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary and d.has("id"):
			out.append(str(d.id))
	return out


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
