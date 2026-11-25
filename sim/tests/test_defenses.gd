## Defensive buildings (shipped data): towers and traps fight in place once
## finished, and units treat them as threats.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")


func _world() -> World:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "loads: %s" % [data.errors])
	return World.new(data, 1, 2)


func _of(w: World, type: String) -> Array[Dictionary]:
	return w.events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_tower_shoots_what_is_in_range_and_never_moves() -> void:
	var w := _world()
	var tower := w.spawn_building("ant_spitter_mound", 0, H.at(30, 30))
	var near := w.spawn_unit("spider_spiderling", 1, H.at(36, 30))
	var far := w.spawn_unit("spider_spiderling", 1, H.at(30, 40))
	near.speed = 0
	far.speed = 0
	var start := tower.position
	var shots := 0
	for i in 100:
		w.step()
		for ev in _of(w, "projectile_spawned"):
			check_eq(ev["target"], near.id, "only the one in range")
			shots += 1
	check(shots >= 2, "fires repeatedly (%d)" % shots)
	var full: int = w.data.units["spider_spiderling"].hp
	check(near.hp < full, "damage lands")
	check_eq(far.hp, full, "out of range is safe")
	check_eq(tower.position, start, "towers do not move")


func test_unfinished_tower_does_not_fire() -> void:
	var w := _world()
	w.spawn_building("ant_spitter_mound", 0, H.at(30, 30), true)
	var t := w.spawn_unit("spider_spiderling", 1, H.at(34, 30))
	t.speed = 0
	w.run(60)
	check_eq(t.hp, w.data.units["spider_spiderling"].hp, "a construction site is harmless")


func test_tower_hits_air_trap_does_not() -> void:
	var w := _world()
	w.data.units["spider_spiderling"].air = true
	var tower := w.spawn_building("ant_spitter_mound", 0, H.at(30, 30))
	var trap := w.spawn_building("spider_web_trap", 1, H.at(60, 30))
	var flyer := w.spawn_unit("spider_spiderling", 1, H.at(34, 30))
	flyer.air = true
	var ant_flyer := w.spawn_unit("ant_worker", 0, H.at(60.8, 30))
	ant_flyer.air = true
	check(w.can_attack(tower, flyer), "acid mound targets air")
	check(not w.can_attack(trap, ant_flyer), "ground trap ignores flyers")


func test_trap_bursts_on_a_cluster() -> void:
	var w := _world()
	w.spawn_building("spider_web_trap", 1, H.at(30, 30))
	var ants: Array = []
	for i in 3:
		var a := w.spawn_unit("ant_worker", 0, H.at(31.5 + i * 0.6, 30))
		a.speed = 0
		ants.append(a)
	w.run(10)
	for a in ants:
		check(a.hp < 120, "ant %d caught in the burst (hp %d)" % [a.id, a.hp])


func test_units_treat_towers_as_threats() -> void:
	var w := _world()
	var tower := w.spawn_building("ant_spitter_mound", 0, H.at(30, 30))
	w.spawn_building("ant_feeder", 0, H.at(38, 34))
	var widow := w.spawn_unit("spider_widow", 1, H.at(37, 30))
	widow.speed = 0
	w.step()
	check_eq(widow.attack_target, tower.id, "the tower that shoots back beats the closer, harmless feeder")
