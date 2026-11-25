## Idle-worker detection and cycling (idle_workers.gd). Headless.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const IdleWorkers = preload("res://scripts/idle_workers.gd")


func test_only_own_workers_doing_nothing_count() -> void:
	var w := H.make_world(1)
	var ws := H.ids_of(w, 0, "ant_worker")
	check_eq(IdleWorkers.list(w, 0), ws, "fresh workers are all idle")
	var node := H.first_id(w, -1, "food_node")
	w.issue(Command.gather(0, 0, [ws[0]] as Array[int], node))
	w.issue(Command.move(0, 0, [ws[1]] as Array[int], H.at(20, 20)))
	w.step()
	var e2 := w.get_entity(ws[2])
	e2.hidden = true
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(3, 3))
	var theirs := w.spawn_unit("ant_worker", 1, H.at(30, 30))
	var idle := IdleWorkers.list(w, 0)
	check(not idle.has(ws[0]), "gathering is busy")
	check(not idle.has(ws[1]), "moving is busy")
	check(not idle.has(ws[2]), "inside a building (hidden) is not idle")
	check(not idle.has(soldier.id), "soldiers are not workers")
	check(not idle.has(theirs.id), "other players' workers do not count")
	check_eq(idle, ws.slice(3), "the rest, lowest id first (%s)" % [idle])


func test_cycling_wraps_around() -> void:
	var ids: Array[int] = [4, 7, 9]
	check_eq(IdleWorkers.next_after(ids, -1), 4, "first")
	check_eq(IdleWorkers.next_after(ids, 4), 7, "next")
	check_eq(IdleWorkers.next_after(ids, 9), 4, "wraps")
	check_eq(IdleWorkers.next_after(ids, 5), 7, "after a worker that left the list")
	check_eq(IdleWorkers.next_after([] as Array[int], 3), -1, "none")


func test_newly_idle_means_it_was_busy() -> void:
	var ids: Array[int] = [3, 5, 8]
	check_eq(IdleWorkers.newly_idle(ids, {5: true, 6: true}), [5] as Array[int], "only 5 was busy before")
	check(IdleWorkers.newly_idle(ids, {}).is_empty(), "new units are not 'finished'")
