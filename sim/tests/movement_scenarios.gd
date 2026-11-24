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
