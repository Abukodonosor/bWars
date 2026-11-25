## Micro orders: hold position, patrol with shift waypoints, stutter-step
## (a move between shots keeps the attack cooldown), focus fire.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


func test_hold_does_not_chase() -> void:
	var w := H.hero_world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_worker", 1, H.at(4, 0))
	foe.speed = 0
	w.issue(Command.hold(0, 0, _ids(s)))
	w.run(60)
	check_eq(s.position, H.at(0, 0), "held: enemy in sight but out of reach is ignored")
	check_eq(s.order, Entity.Order.HOLD, "still holding")
	check_eq(foe.hp, 40, "not attacked")
	foe.position = H.at(0.9, 0)
	H.step_until(w, "attacked", 40)
	check(foe.hp < 40, "hits what walks into range")
	check_eq(s.position, H.at(0, 0), "without moving")


func test_patrol_loops_between_points() -> void:
	var w := H.hero_world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w.issue(Command.patrol(0, 0, _ids(s), H.at(5, 0)))
	var max_x := 0
	var returned := false
	for i in 200:
		w.step()
		max_x = maxi(max_x, s.position.x)
		if max_x >= H.at(4.4, 0).x and s.position.x <= H.at(0.6, 0).x:
			returned = true
	check(max_x >= H.at(4.5, 0).x, "reaches the far point")
	check(returned, "comes back to the start")
	check_eq(s.order, Entity.Order.PATROL, "keeps patrolling")


func test_shift_patrol_adds_waypoints() -> void:
	var w := H.hero_world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w.issue(Command.patrol(0, 0, _ids(s), H.at(5, 0)))
	w.issue(Command.patrol(1, 0, _ids(s), H.at(5, 5), true))
	w.run(2)
	check_eq(s.patrol.size(), 3, "start, A, B")
	check(s.queue.is_empty(), "extends the loop rather than queueing")
	var visited_b := false
	for i in 300:
		w.step()
		if Fixed.dist(s.position, H.at(5, 5)) <= s.radius:
			visited_b = true
	check(visited_b, "walks the shift waypoint")


func test_patrol_fights_on_the_way() -> void:
	var w := H.hero_world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_worker", 1, H.at(6, 2))
	foe.speed = 0
	w.issue(Command.patrol(0, 0, _ids(s), H.at(10, 0)))
	check(not H.step_until(w, "attacked", 200).is_empty(), "engages an enemy met on patrol")


func test_stutter_step_keeps_cooldown() -> void:
	var w := H.hero_world()
	var c := w.spawn_unit("test_caster", 0, H.at(0, 0))
	c.ability_state.autocast.clear()
	c.ability_state.levels.erase("test_venom")
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	foe.speed = 0
	w.issue(Command.attack(0, 0, _ids(c), foe.id))
	var first := H.step_until(w, "attacked")
	var t_first := w.tick - 1
	check(not first.is_empty(), "first shot")
	# Step back right after the damage point, then re-attack.
	w.issue(Command.move(w.tick, 0, _ids(c), H.at(-1, 0)))
	w.step()
	check(c.position.x < 0, "moves on the very next tick (no backswing lock)")
	w.run(5)
	w.issue(Command.attack(w.tick, 0, _ids(c), foe.id))
	H.step_until(w, "attacked")
	check_eq(w.tick - 1 - t_first, 20, "next shot exactly one cooldown later: moving neither resets nor skips it")


func test_focus_fire_all_on_one() -> void:
	var w := H.hero_world()
	var army: Array[int] = []
	for i in 5:
		army.append(w.spawn_unit("ant_soldier", 0, H.at(i, 0)).id)
	var a := w.spawn_unit("ant_soldier", 1, H.at(2, 2))
	var b := w.spawn_unit("ant_soldier", 1, H.at(0, 1.5))
	a.hp = 1000
	b.hp = 1000
	w.issue(Command.attack(0, 0, army, a.id))
	w.run(60)
	check_eq(b.hp, 1000, "nobody hits the closer enemy")
	check(a.hp < 1000 - 5 * 4, "all five hit the focus target")
