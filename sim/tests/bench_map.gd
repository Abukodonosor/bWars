## Headless sim benchmark on a shipped map (no window):
##   godot --headless --path client -s res://sim/tests/bench_map.gd -- [map_id] [units_per_side] [ticks]
## Defaults: grand_meadow, 40, 1200. Prints ms per tick for an idle map (starts and creeps only)
## and for two armies with heroes attack-moving across the map through creep camps.
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var map_id: String = args[0] if args.size() > 0 else "grand_meadow"
	var per_side: int = int(args[1]) if args.size() > 1 else 40
	var ticks: int = int(args[2]) if args.size() > 2 else 1200
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var path := ProjectSettings.globalize_path("res://").path_join("../maps/%s.json" % map_id).simplify_path()
	var map: MapData = MapData.load_file(path)
	if not data.is_valid() or not map.is_valid():
		printerr("invalid: %s %s" % [data.errors, map.errors])
		quit(1)
		return
	print("map %s: %dx%d cells, %d camps, %d creeps" % [map_id, map.width, map.height, map.creep_camps.size(), map.units.size()])
	_run(data, map, 0, ticks, "idle (starts + creeps)")
	_run(data, map, per_side, ticks, "%d units + hero per side attack-moving" % per_side)
	quit(0)


func _run(data, map: MapData, per_side: int, ticks: int, label: String) -> void:
	var w := World.new(data, 7, map.players)
	var starts := MapSetup.read_faction_starts(DataLoader.default_data_dir())
	MapSetup.populate(w, map, {0: "ants", 1: "spiders"}, starts)
	var units := {0: ["ant_soldier", "ant_spitter", "hero_queen_ant"], 1: ["spider_spiderling", "spider_weaver", "hero_matriarch_spider"]}
	var locs: Array[Vector2i] = []
	for s in map.start_locations:
		locs.append(Vector2i(Fixed.from_float(s["x"]), Fixed.from_float(s["y"])))
	if per_side > 0:
		for p in 2:
			var ids: Array[int] = []
			var hero := w.spawn_unit(units[p][2], p, locs[p] + Vector2i(0, 6000))
			ids.append(hero.id)
			for i in per_side:
				var off := Vector2i((i % 8) * 1200 - 4200, (i / 8) * 1200 + 8000)
				if p == 1:
					off = -off
				ids.append(w.spawn_unit(units[p][i % 2], p, locs[p] + off).id)
			w.issue(Command.attack_move(0, p, ids, locs[1 - p]))
	var worst := 0
	var t0 := Time.get_ticks_usec()
	for i in ticks:
		var s := Time.get_ticks_usec()
		w.step()
		worst = maxi(worst, Time.get_ticks_usec() - s)
	var total := Time.get_ticks_usec() - t0
	var alive := 0
	for e in w.entities():
		if e.is_unit():
			alive += 1
	print("  %-44s %6.3f ms/tick avg, %6.2f ms worst, %d units alive after %d ticks (%.0f%% of a 50 ms tick budget)" % [
		label, total / 1000.0 / ticks, worst / 1000.0, alive, ticks, total / 10.0 / ticks / 50.0])
