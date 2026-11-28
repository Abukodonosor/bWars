## One-off loader check (not a test suite): loads the shipped data with the real
## loader, prints its errors, buildings per race and what the tech map shows
## for the towers, healers and siege buildings.
##   godot --headless --path client -s res://sim/tests/_load_check.gd
extends SceneTree

const Loader = preload("res://sim/data_loader.gd")
const GraphModel = preload("res://scripts/techmap/graph_model.gd")
const Sources = preload("res://scripts/techmap/techmap_sources.gd")
const KEY := ["mutation_tower", "upgrade_spire", "healing", "siege"]


func _init() -> void:
	var data = Loader.load_dir(Loader.default_data_dir())
	for e in data.errors:
		print("ERR ", e)
	print("errors=%d buildings=%d units=%d" % [data.errors.size(), data.buildings.size(), data.units.size()])
	for f in ["ants", "spiders", "termites", "centipedes", "wasps", "parasites"]:
		var g: Dictionary = GraphModel.build(data, f, "", Sources.load_upgrades())
		var n := 0
		for id: String in g["nodes"]:
			if g["nodes"][id]["kind"] == "building":
				n += 1
		print("%s: %d buildings on the tech map" % [f, n])
		for e: Dictionary in g["edges"]:
			if e["kind"] in ["at", "research"] and KEY.any(func(k: String) -> bool: return str(e["from"]).contains(k)):
				print("  %s -> %s (%s)" % [e["from"], e["to"], e["kind"]])
	quit(1 if data.errors.size() > 0 else 0)
