## One-off loader check (not a test suite): loads the shipped data with the real
## loader and prints its errors.
##   godot --headless --path client -s res://sim/tests/_load_check.gd
extends SceneTree

const Loader = preload("res://sim/data_loader.gd")


func _init() -> void:
	var data = Loader.load_dir(Loader.default_data_dir())
	for e in data.errors:
		print("ERR ", e)
	print("errors=%d buildings=%d units=%d" % [data.errors.size(), data.buildings.size(), data.units.size()])
	quit(1 if data.errors.size() > 0 else 0)
