## Follow order (sim/follow.gd, docs/FOLLOW.md): escort slots, hostile chase,
## end on death or a new order, shift-queue.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Follow = preload("res://sim/follow.gd")


func _world() -> World:
	var w := World.new(H.fixture_data(), 1, 2)
	return w


func _ids(units: Array) -> Array[int]:
	var out: Array[int] = []
	for u: Entity in units:
		out.append(u.id)
	return out


func test_escort_keeps_slots_around_a_moving_target() -> void:
	var w := _world()
	var lead := w.spawn_unit("ant_worker", 0, H.at(0, 0))
	var squad: Array = []
	for i in 3:
		squad.append(w.spawn_unit("ant_soldier", 0, H.at(-6, -3 + i * 3)))
	w.issue(Command.follow(0, 0, _ids(squad), lead.id))
	check(not H.step_until(w, "follow_started", 3).is_empty(), "follow_started")
	w.issue(Command.move(w.tick, 0, [lead.id] as Array[int], H.at(20, 0)))
	w.run(20 * 12)
	for u: Entity in squad:
		var want := Follow.follow_distance(u, lead)
		var d := Fixed.dist(u.position, lead.position)
		check(absi(d - want) <= Fixed.SCALE * 3 / 4, "unit %d at follow distance (%d vs %d)" % [u.id, d, want])
		check_eq(u.order, Entity.Order.FOLLOW, "still following")
	for i in squad.size():
		for j in range(i + 1, squad.size()):
			check(Fixed.dist(squad[i].position, squad[j].position) > Fixed.SCALE / 2, "separate slots")
	check_eq(lead.hp, w.max_hp(lead), "escort never attacks the friendly")


func test_hostile_chase_attacks_and_ends_on_death() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var prey := w.spawn_unit("ant_worker", 1, H.at(5, 0))
	w.issue(Command.follow(0, 0, [s.id] as Array[int], prey.id))
	var ev := H.step_until(w, "follow_ended", 20 * 60)
	check(not prey.alive, "chased and killed")
	check_eq(ev.get("reason", ""), "target_died", "ended on the target's death")
	check_eq(s.order, Entity.Order.IDLE, "back to idle")


func test_other_order_replaces_it() -> void:
	var w := _world()
	var lead := w.spawn_unit("ant_worker", 0, H.at(0, 0))
	var s := w.spawn_unit("ant_soldier", 0, H.at(-4, 0))
	w.issue(Command.follow(0, 0, [s.id] as Array[int], lead.id))
	w.run(5)
	w.issue(Command.move(w.tick, 0, [s.id] as Array[int], H.at(-10, 0)))
	var ev := H.step_until(w, "follow_ended", 5)
	check_eq(ev.get("reason", ""), "replaced", "a move replaces the follow")
	check(w.follow.following.is_empty(), "nothing left")


func test_shift_queue_and_errors() -> void:
	var w := _world()
	var lead := w.spawn_unit("ant_worker", 0, H.at(10, 0))
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w.issue(Command.move(0, 0, [s.id] as Array[int], H.at(3, 0)))
	w.issue(Command.follow(0, 0, [s.id] as Array[int], lead.id, true))
	check(H.step_until(w, "follow_started", 20 * 10).get("unit", -1) == s.id, "queued follow starts after the move")
	w.issue(Command.follow(w.tick, 0, [s.id] as Array[int], s.id))
	w.step()
	check(H.has_event(w, "rejected"), "cannot follow itself")
	var c = Command.follow(1, 0, [1] as Array[int], 2, true)
	check_eq(Command.from_dict(c.to_dict()).type, Command.Type.FOLLOW, "serialises")
