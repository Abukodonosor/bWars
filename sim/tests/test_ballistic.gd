## Ballistic shells (catapults, volleys): attack.trajectory, the flight data
## the client draws arcs from, landing on the aimed ground point, splash with
## falloff, missing a target that moved, no friendly fire, bonus against
## structures, barrages, and determinism. Uses the shipped catapults.
extends "test_case.gd"

const H = preload("helpers.gd")
const RB = preload("roster_battle.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Combat = preload("res://sim/combat.gd")


func _world() -> World:
	var w := World.new(RB.data_for(), 5, 2)
	w.configure_day_night({})
	return w


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


func _hold(w: World, e: Entity) -> Entity:
	w.issue(Command.hold(0, e.owner, _ids(e)))
	if e.ability_state != null:
		e.ability_state.autocast.clear()
	return e


func _damage_to(w: World, id: int) -> int:
	var n := 0
	for ev in H.events_of(w, "damaged"):
		if ev["id"] == id:
			n += ev["amount"]
	return n


func test_trajectory_from_data() -> void:
	var data := RB.data_for()
	check_eq(data.units["ant_bombardier_beetle"].trajectory, "ballistic", "catapult beetle lobs shells")
	check_eq(data.units["spider_silk_slinger"].trajectory, "ballistic", "silk sling lobs shells")
	check_eq(data.units["ant_thorn_archer"].trajectory, "direct", "archers shoot straight")
	check_eq(data.units["spider_weaver"].trajectory, "homing", "homing stays the default")
	check(data.units["ant_bombardier_beetle"].arc_height > 0, "ballistic shells have an arc height")
	check(not data.units["ant_bombardier_beetle"].can_target_air(), "a ground shell never targets flyers")


func test_shell_lands_on_the_aimed_point_with_flight_data() -> void:
	var w := _world()
	var cat := _hold(w, w.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0)))
	var target := _hold(w, w.spawn_unit("spider_trapdoor", 1, H.at(9, 0)))
	w.issue(Command.attack(0, 0, _ids(cat), target.id))
	var spawned := H.step_until(w, "projectile_spawned", 200)
	check_eq(spawned.get("trajectory"), "ballistic", "spawn event says ballistic")
	var p = w.projectiles()[0]
	var expect_ticks := ceili(float(Fixed.dist(p.launch_pos, p.aim)) / p.speed)
	check_eq(p.flight_ticks, expect_ticks, "flight time follows the distance")
	check_eq(spawned.get("flight_ticks"), expect_ticks, "and is in the spawn event")
	check(p.arc_height > 0, "the client gets an arc height")
	var last := -1
	var monotonic := true
	var aim: Vector2i = p.aim
	var impact := {}
	for i in 200:
		if not w.projectiles().is_empty():
			var prog: int = w.projectiles()[0].progress_milli()
			monotonic = monotonic and prog >= last
			last = prog
		w.step()
		var evs := H.events_of(w, "projectile_impact")
		if not evs.is_empty():
			impact = evs[0]
			break
	check(monotonic, "normalized progress only grows")
	check(last >= 0 and last <= 1000, "progress stays in 0..1000")
	check_eq(impact.get("pos"), aim, "the shell lands on the aimed ground point")
	check(impact.get("hit", false), "a target that stood still is hit")


func test_splash_falls_off_toward_the_edge() -> void:
	var w := _world()
	var cat := _hold(w, w.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0)))
	var centre := _hold(w, w.spawn_unit("spider_weaver", 1, H.at(8, 0)))
	var edge := _hold(w, w.spawn_unit("spider_weaver", 1, H.at(8, 2.4)))
	var outside := _hold(w, w.spawn_unit("spider_weaver", 1, H.at(8, 4.0)))
	w.issue(Command.attack(0, 0, _ids(cat), centre.id))
	H.step_until(w, "projectile_impact", 300)
	var d_centre := _damage_to(w, centre.id)
	var d_edge := _damage_to(w, edge.id)
	check(d_centre > 0 and d_edge > 0, "centre and edge are both hit (%d, %d)" % [d_centre, d_edge])
	check(d_edge < d_centre and d_edge * 2 >= d_centre, "the edge takes less, but at least half (%d vs %d)" % [d_edge, d_centre])
	check_eq(_damage_to(w, outside.id), 0, "nothing outside the splash circle")
	check_eq(Combat.falloff_pct(50, 0, 2000), 100, "full damage in the core")
	check_eq(Combat.falloff_pct(50, 2000, 2000), 50, "50% at the edge")


func test_shell_misses_a_target_that_moved_away() -> void:
	var w := _world()
	var cat := _hold(w, w.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0)))
	var runner := w.spawn_unit("yellow_runner", 1, H.at(9, 0))
	_hold(w, runner)
	w.issue(Command.attack(0, 0, _ids(cat), runner.id))
	H.step_until(w, "projectile_spawned", 200)
	w.issue(Command.move(w.tick, 1, _ids(runner), H.at(9, 12)))
	var impact := H.step_until(w, "projectile_impact", 300)
	check_eq(impact.get("hit"), false, "the shell misses a unit that ran off the spot")
	check_eq(runner.hp, w.max_hp(runner), "and its splash does not reach it")


func test_no_friendly_fire() -> void:
	var w := _world()
	var cat := _hold(w, w.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0)))
	var target := _hold(w, w.spawn_unit("spider_trapdoor", 1, H.at(8, 0)))
	var friend := _hold(w, w.spawn_unit("ant_soldier", 0, H.at(8, 0.8)))
	# Nobody fights in melee here: only the shell can hurt the friend.
	friend.attack_cooldown = 100000
	target.attack_cooldown = 100000
	w.issue(Command.attack(0, 0, _ids(cat), target.id))
	H.step_until(w, "projectile_impact", 300)
	check(target.hp < w.max_hp(target), "the enemy is hit")
	check_eq(friend.hp, w.max_hp(friend), "an own unit in the splash is untouched")


func test_one_shell_kills_small_units() -> void:
	var w := _world()
	var cat := _hold(w, w.spawn_unit("spider_silk_slinger", 0, H.at(0, 0)))
	var workers: Array[Entity] = []
	for y in [0.0, 0.9, -0.9]:
		workers.append(_hold(w, w.spawn_unit("ant_worker", 1, H.at(8, y))))
	w.issue(Command.attack(0, 0, _ids(cat), workers[0].id))
	H.step_until(w, "projectile_impact", 300)
	w.step()
	var dead := 0
	for e in workers:
		if not e.alive:
			dead += 1
	check_eq(dead, 3, "one sling shot kills a bunch of workers")


func test_bonus_against_structures() -> void:
	var w := _world()
	var cat := w.spawn_unit("ant_bombardier_beetle", 0, H.at(0, 0))
	var mound := w.spawn_building("ant_spitter_mound", 1, H.at(20, 0))
	var ad = w.data.attack_def("ant_bombardier_beetle")
	var vs_building: int = w.combat.damage_for(ad, mound, cat)
	var plain: int = w.damage_against(ad.attack_damage * w.data.damage_percent("acid", "structure") / 100, w._armor(mound))
	check(vs_building >= plain * 125 / 100, "bonus_vs structure adds 30%% on top of the acid row (%d vs %d)" % [vs_building, plain])


func test_barrage_lands_a_cluster_of_shells() -> void:
	var w := _world()
	var v := w.spawn_unit("ant_thorn_volleyer", 0, H.at(0, 0))
	v.ability_state.autocast.clear()
	var clump: Array[Entity] = []
	for y in [-0.9, 0.0, 0.9]:
		clump.append(_hold(w, w.spawn_unit("spider_weaver", 1, H.at(7, y))))
	var aim := H.at(7, 0)
	w.issue(Command.cast(0, 0, _ids(v), "ant_thorn_barrage", -1, aim))
	var shells := 0
	var landed: Array[Vector2i] = []
	for i in 200:
		w.step()
		for ev in w.events:
			if ev["type"] == "projectile_spawned" and ev["trajectory"] == "ballistic":
				shells += 1
			if ev["type"] == "projectile_impact":
				landed.append(ev["pos"])
		if shells > 0 and landed.size() == shells:
			break
	check_eq(shells, 7, "the barrage looses 7 shells")
	check_eq(landed.size(), 7, "all of them land")
	var inside := true
	for pos in landed:
		inside = inside and Fixed.dist(pos, aim) <= Fixed.from_float(2.5) + 1
	check(inside, "every shell lands within the barrage radius")
	var hurt := 0
	for e in clump:
		if e.hp < w.max_hp(e):
			hurt += 1
	check_eq(hurt, 3, "the clump is hit")


func test_ballistic_battle_is_deterministic() -> void:
	var data := RB.data_for()
	var a := RB.army(data, [["ant_bombardier_beetle", 0.4], ["ant_thorn_volleyer", 0.3], ["ant_soldier", 0.3]], 1500)
	var b := RB.army(data, [["spider_silk_slinger", 0.4], ["spider_needle_storm", 0.3], ["spider_trapdoor", 0.3]], 1500)
	var r1 := RB.fight(data, a, b, RB.Formation.CLUMP, RB.Formation.CLUMP, "", 900, 13)
	var r2 := RB.fight(data, a, b, RB.Formation.CLUMP, RB.Formation.CLUMP, "", 900, 13)
	check_eq(r1.hash, r2.hash, "same shells, same landings, same state")
	print("        ballistic battle hash %d after %d ticks" % [r1.hash, r1.ticks])
