## Headless test runner:
##   godot --headless --path client -s res://sim/tests/run_tests.gd
## Exits 0 when every test passes, 1 otherwise (for CI).
extends SceneTree

const SUITES := [
	preload("test_fixed.gd"),
	preload("test_data_loader.gd"),
	preload("test_world.gd"),
	preload("test_mutation.gd"),
	preload("test_determinism.gd"),
	preload("test_map.gd"),
]


## A GDScript runtime error aborts only the failing function, so a crashing
## test would otherwise look green. Counting logged errors catches that.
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
	var passed := 0
	var failed := 0
	for suite: GDScript in SUITES:
		var suite_name := suite.resource_path.get_file().get_basename()
		for m in suite.get_script_method_list():
			var method: String = m["name"]
			if not method.begins_with("test_"):
				continue
			var t: RefCounted = suite.new()
			var errors_before := errors.count
			t.call(method)
			var fails: Array[String] = t.get("failures")
			if errors.count != errors_before:
				fails.append("engine/script error: %s" % errors.last)
			if fails.is_empty():
				passed += 1
				print("  ok    %s.%s" % [suite_name, method])
			else:
				failed += 1
				print("  FAIL  %s.%s" % [suite_name, method])
				for f in fails:
					print("          - %s" % f)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
