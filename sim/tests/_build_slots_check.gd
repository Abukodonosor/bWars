## Builder spots check (headless, prints numbers):
##   godot --headless --path client -s res://sim/tests/_build_slots_check.gd
## Places 1, 3 and 8 workers around a small, a large and a long building,
## lets them walk up and build, and prints for each case: every worker's
## distance to the footprint edge (must be > 0, outside), the smallest gap
## between two builders (must be >= 0: touching is fine, overlap is not),
## the tick each one started working, path length versus straight distance,
## and 'orbit' (how far around the centre a worker swept; 0 = under 90 deg).
extends SceneTree

const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")
const BuildSlots = preload("res://sim/build_slots.gd")

const CASES := [["ant_house", "small"], ["ant_hive", "large"], ["centipede_chitin_palisade", "long"]]


func _initialize() -> void:
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	var bad := 0
	for c in CASES:
		for n in [1, 3, 8]:
			bad += _case(data, c[0], c[1], n)
	print("build slots: %s" % ("ok" if bad == 0 else "%d problems" % bad))
	quit(0 if bad == 0 else 1)


func _case(data, type_id: String, label: String, n: int) -> int:
	var w := World.new(data, 1, 2)
	w.players[0]["food"] = 99999
	w.players[0]["minerals"] = 99999
	var worker := "centipede_grub" if type_id.begins_with("centipede") else "ant_worker"
	var site_pos := Vector2i(30 * Fixed.SCALE, 30 * Fixed.SCALE)
	var hall := "centipede_hollow" if type_id.begins_with("centipede") else "ant_hive"
	if type_id != hall:
		w.spawn_building(hall, 0, Vector2i(5 * Fixed.SCALE, 5 * Fixed.SCALE))
	var ids: Array[int] = []
	var start := {}
	for i in n:
		# Workers come from one side (south-west), spread a little.
		var e = w.spawn_unit(worker, 0, site_pos + Vector2i(-9000 - (i % 3) * 900, -8000 - (i / 3) * 900))
		ids.append(e.id)
		start[e.id] = e.position
	w.issue(Command.build_group(0, 0, ids, type_id, site_pos))
	var path := {}
	var last := start.duplicate()
	var sweep := {}
	var joined := {}
	var full := 0
	for t in 20 * 40:
		w.step()
		for ev in w.events:
			if ev["type"] == "construction_worker_joined":
				joined[ev["worker"]] = w.tick
			elif ev["type"] == "rejected" and str(ev["reason"]).contains("full"):
				full += 1
		for id in ids:
			var e = w.get_entity(id)
			path[id] = int(path.get(id, 0)) + Fixed.dist(last[id], e.position)
			var a0: float = Vector2(last[id] - site_pos).angle()
			var a1: float = Vector2(e.position - site_pos).angle()
			sweep[id] = float(sweep.get(id, 0.0)) + absf(wrapf(a1 - a0, -PI, PI))
			last[id] = e.position
		if joined.size() + full >= n:
			break
	var site = null
	for e in w.entities():
		if e.type_id == type_id:
			site = e
	var bad := 0
	if site == null:
		print("%s: no site" % type_id)
		return 1
	var min_gap := 1 << 30
	var line := "%-26s %-6s n=%d (crew max %d):" % [type_id, label, n, site.build_slots.size()]
	var crew: Array[int] = []
	for id in ids:
		if joined.has(id) or w.get_entity(id).order == 5:
			crew.append(id)
	ids = crew
	for i in ids.size():
		var e = w.get_entity(ids[i])
		var edge: int = BuildSlots._edge_dist(site, e.position) - e.radius
		for j in range(i + 1, ids.size()):
			var o = w.get_entity(ids[j])
			min_gap = mini(min_gap, Fixed.dist(e.position, o.position) - e.radius - o.radius)
		var straight := Fixed.dist(start[ids[i]], e.position)
		var orbit: int = 1 if float(sweep[ids[i]]) > PI / 2 else 0
		line += " [edge %.2f, tick %s, path %.1f/%.1f, orbit %d]" % [edge / 1000.0, joined.get(ids[i], "-"),
			path[ids[i]] / 1000.0, straight / 1000.0, orbit]
		if edge < -Fixed.SCALE / 20 or not joined.has(ids[i]) or orbit != 0:
			bad += 1
	if n > 1:
		line += " min gap %.2f" % (min_gap / 1000.0)
		if min_gap < -Fixed.SCALE / 10:
			bad += 1
	print(line)
	return bad
