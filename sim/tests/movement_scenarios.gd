## Shared large-scale movement scenarios for tests and the benchmark.
extends RefCounted

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")

## 64x64 cells of 2 world units (128x128 units, like Twin Hollows).
const MAP_CELLS := 64
const MAP_CELL := 2000


## A map with a river down the middle (two fords) and a few buildings, and
## `count` units of player 0 in four blocks on the west bank: ground units
## of three speeds plus ~1/8 flyers. Each block gets a group move to the
## east bank, then a shift-queued waypoint back toward the middle.
static func river_crossing(count: int, seed_value: int = 1) -> World:
	var w := World.new(H.fixture_data(), seed_value, 2)
	var passable := PackedByteArray()
	var diggable := PackedByteArray()
	passable.resize(MAP_CELLS * MAP_CELLS)
	diggable.resize(MAP_CELLS * MAP_CELLS)
	for y in MAP_CELLS:
		for x in MAP_CELLS:
			var river := (x == 31 or x == 32) and not (y >= 14 and y <= 17) and not (y >= 46 and y <= 49)
			passable[y * MAP_CELLS + x] = 0 if river else 1
	w.set_terrain(MAP_CELLS, MAP_CELLS, MAP_CELL, passable, diggable)
	w.map_bounds = Rect2i(0, 0, MAP_CELLS * MAP_CELL, MAP_CELLS * MAP_CELL)
	for p: Vector2 in [Vector2(40, 30), Vector2(40, 64), Vector2(40, 98), Vector2(88, 50), Vector2(88, 80)]:
		w.spawn_building("chitin_forge", 0, H.at(p.x, p.y))
	var types := ["ant_soldier", "ant_worker", "ant_spitter", "ant_soldier", "ant_worker", "ant_spitter", "ant_soldier", "ant_flyer"]
	var blocks: Array[Array] = [[], [], [], []]
	var per_row := 10
	for i in count:
		var b := i % 4
		var k := i / 4
		var origin := Vector2(8 + (b % 2) * 26, 12 + (b / 2) * 56)
		var pos := origin + Vector2((k % per_row) * 1.6, (k / per_row) * 1.6)
		blocks[b].append(w.spawn_unit(types[i % types.size()], 0, H.at(pos.x, pos.y)).id)
	var goals := [Vector2(104, 20), Vector2(110, 60), Vector2(104, 100), Vector2(96, 110)]
	for b in 4:
		var ids: Array[int] = []
		ids.assign(blocks[b])
		w.issue(Command.move(0, 0, ids, H.at(goals[b].x, goals[b].y), false, b == 3))
		w.issue(Command.move(0, 0, ids, H.at(80, 64), true))
	return w


## Fraction of units (percent) whose id-ordered neighbours overlap by more
## than `slack` (fixed-point) right now, and the worst overlap.
static func overlap_stats(w: World, slack: int) -> Dictionary:
	var units := []
	for e in w.entities():
		if e.alive and e.is_unit() and not e.hidden and not e.air:
			units.append(e)
	var bad := 0
	var worst := 0
	for i in units.size():
		var a = units[i]
		for j in range(i + 1, units.size()):
			var b = units[j]
			var reach: int = a.radius + b.radius
			var dx: int = a.position.x - b.position.x
			var dy: int = a.position.y - b.position.y
			if absi(dx) >= reach or absi(dy) >= reach:
				continue
			var d := Fixed.isqrt(dx * dx + dy * dy)
			if reach - d > slack:
				bad += 1
			worst = maxi(worst, reach - d)
	return {"pairs": bad, "worst": worst}


## Two armies of count/2 (melee + ranged mix) on open ground 40 units
## apart, both attack-moving through each other: chasing, range stops,
## target scans and deaths every tick.
static func battle(count: int, seed_value: int = 1) -> World:
	var w := World.new(H.fixture_data(), seed_value, 2)
	var per_side := count / 2
	var types := ["ant_soldier", "ant_spitter", "ant_soldier", "ant_burrower"]
	for p in 2:
		var ids: Array[int] = []
		var x0 := 20.0 if p == 0 else 60.0
		for i in per_side:
			var pos := Vector2(x0 + (i % 10) * 1.4 * (1 if p == 0 else -1), 10 + (i / 10) * 1.4)
			ids.append(w.spawn_unit(types[i % types.size()], p, H.at(pos.x, pos.y)).id)
		w.issue(Command.attack_move(0, p, ids, H.at(80.0 - x0 + 0.0 if p == 0 else 0.0, 24)))
	return w


## Two bases: per side a hive, 4 resource nodes and count/8 workers
## gathering, and the rest of the side's units standing as an idle army
## (they scan for targets every tick but nothing is in range).
static func economy(count: int, seed_value: int = 1) -> World:
	var w := World.new(H.fixture_data(), seed_value, 2)
	var per_side := count / 2
	var workers := count / 8
	for p in 2:
		var ox := 0.0 if p == 0 else 100.0
		w.spawn_building("ant_hive", p, H.at(ox, 0))
		var nodes: Array[int] = []
		for k in 4:
			nodes.append(w.spawn_resource("minerals" if k % 2 else "food", 100000, H.at(ox - 9 + k * 6, 10)).id)
		for i in workers:
			var u := w.spawn_unit("ant_worker", p, H.at(ox - 6 + (i % 12), 4 + (i / 12)))
			w.issue(Command.gather(0, p, [u.id] as Array[int], nodes[i % 4]))
		for i in per_side - workers:
			w.spawn_unit("ant_soldier" if i % 2 else "ant_spitter", p, H.at(ox - 12 + (i % 16) * 1.5, -8 - (i / 16) * 1.5))
	return w


## river_crossing with no orders: everything stands still.
static func idle(count: int, seed_value: int = 1) -> World:
	var w := river_crossing(count, seed_value)
	w.queue = (w.queue as Object).get_script().new()
	return w


## Shipped data, ants vs spiders: per side a hero, ranged units that fire
## projectiles (Spitter, Weaver, Widow), melee units with abilities
## (Soldier charge, autocast Acid Arc) and workers, attack-moving through
## each other. Exercises projectiles, windups, abilities and heroes.
static func war(count: int, seed_value: int = 1) -> World:
	const DataLoader = preload("res://sim/data_loader.gd")
	var w := World.new(DataLoader.load_dir(DataLoader.default_data_dir()), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	var per_side := count / 2
	var rosters := [["ant_soldier", "ant_spitter", "ant_soldier", "ant_major", "ant_spitter", "ant_worker"],
		["spider_trapdoor", "spider_weaver", "spider_widow", "spider_weaver", "spider_trapdoor", "spider_spiderling"]]
	var heroes := ["hero_queen_ant", "hero_matriarch_spider"]
	for p in 2:
		var ids: Array[int] = []
		var x0 := 20.0 if p == 0 else 70.0
		var dir := 1.0 if p == 0 else -1.0
		ids.append(w.spawn_unit(heroes[p], p, H.at(x0 - 3 * dir, 30)).id)
		for i in per_side - 1:
			var pos := Vector2(x0 - (i % 12) * 1.6 * dir, 18 + (i / 12) * 1.6)
			ids.append(w.spawn_unit(rosters[p][i % 6], p, H.at(pos.x, pos.y)).id)
		w.issue(Command.attack_move(0, p, ids, H.at(70.0 if p == 0 else 20.0, 30)))
	return w
