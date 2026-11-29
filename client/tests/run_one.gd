## One suite by name, for quick iteration:
##   godot --headless --path client -s res://tests/run_one.gd -- test_teams
extends SceneTree

const TestRunner = preload("res://sim/tests/test_runner.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var name := args[0] if not args.is_empty() else ""
	var path := "res://tests/%s.gd" % name
	if name.is_empty() or not ResourceLoader.exists(path):
		push_error("usage: run_one.gd -- <suite name, e.g. test_icons>")
		quit(2)
		return
	quit(0 if TestRunner.run([load(path)]) == 0 else 1)
