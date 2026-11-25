## Nobody stands on anybody: hard minimum separation of half the radii sum,
## resting units fully apart, on both layers, deterministic.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")


## Over all pairs on the same layer: the smallest distance / radii-sum ratio
## (permille), and the median over units of the nearest-neighbour ratio.
static func _ratios(units: Array) -> Dictionary:
	var min_r := 1 << 30
	var nearest: Array[int] = []
	for a: Entity in units:
		var best := 1 << 30
		for b: Entity in units:
			if a == b or a.air != b.air:
				continue
			var ratio := Fixed.dist(a.position, b.position) * 1000 / (a.radius + b.radius)
			best = mini(best, ratio)
			min_r = mini(min_r, ratio)
		nearest.append(best)
	nearest.sort()
	return {"min": min_r, "median": nearest[nearest.size() / 2] if not nearest.is_empty() else 0}


func _pile(count: int, type_id: String, ticks: int) -> Array:
	var w := H.make_world(5)
	var units: Array = []
	for i in count:
		units.append(w.spawn_unit(type_id, 0, H.at(30, 30)))
	w.run(ticks)
	return [w, units]


func test_ten_on_one_point_spread_out() -> void:
	var r: Array = _pile(10, "ant_soldier", 200)
	var s := _ratios(r[1])
	check(s["min"] >= 500, "no pair closer than half the radii sum (min %d permille)" % s["min"])
	check(s["median"] >= 950, "resting distance about the full radii sum (median %d permille)" % s["median"])


func test_hundred_on_one_point_spread_out_deterministically() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var r: Array = _pile(100, "ant_soldier", 400)
		var s := _ratios(r[1])
		check(s["min"] >= 500, "no pair closer than half the radii sum (min %d permille)" % s["min"])
		check(s["median"] >= 950, "resting distance about the full radii sum (median %d permille)" % s["median"])
		hashes.append((r[0] as World).state_hash())
	check_eq(hashes[1], hashes[0], "same pile, same hash")


func test_air_units_spread_out_too() -> void:
	var r: Array = _pile(30, "ant_flyer", 300)
	var s := _ratios(r[1])
	check(s["min"] >= 500, "flyers: min %d permille" % s["min"])
	check(s["median"] >= 950, "flyers: median %d permille" % s["median"])


## While a clump walks it may compress, but never below the hard minimum.
func test_moving_clump_keeps_the_hard_minimum() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = []
	var units: Array = []
	for i in 40:
		var u := w.spawn_unit("ant_soldier", 0, H.at(20 + (i % 8) * 1.1, 20 + (i / 8) * 1.1))
		ids.append(u.id)
		units.append(u)
	w.issue(Command.attack_move(0, 0, ids, H.at(30, 24)))
	var worst := 1 << 30
	for i in 300:
		w.step()
		if i > 5:
			worst = mini(worst, _ratios(units)["min"])
	check(worst >= 500, "walking clump never closer than half (min %d permille)" % worst)


func test_heroes_and_summons_are_solid() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "data loads")
	var q: GameData.UnitDef = data.units["hero_queen_ant"]
	check_eq(q.radius, 1000, "hero radius from its collision block")
	check_eq(q.mass, 1000, "hero mass from its collision block")
	var w := World.new(data, 1, 2)
	var spots: Array[Vector2i] = []
	for i in 6:
		var p := w.free_spot_for("ant_broodling", H.at(30, 30))
		spots.append(p)
		w.spawn_unit("ant_broodling", 0, p)
	var r: int = data.units["ant_broodling"].radius
	var ok := true
	for a in spots.size():
		for b in range(a + 1, spots.size()):
			ok = ok and Fixed.dist(spots[a], spots[b]) >= 2 * r
	check(ok, "summons and eggs land on free spots: %s" % [spots])
