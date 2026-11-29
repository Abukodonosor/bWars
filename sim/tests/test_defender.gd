## Every unit can attack; idle workers and healers only fight back
## (sim/defender.gd). Uses the shipped data.
extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")

## Map hazards and invulnerable ground pools are effects, not units; a pupa
## is a stationary cocoon with no attack by design (docs/TERMITES.md).
const EXEMPT_TAGS: Array[String] = ["hazard", "ground_effect", "pupa"]


func _world() -> World:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	return World.new(data, 1, 2)


func test_every_unit_has_an_attack() -> void:
	var w := _world()
	for id: String in w.data.units:
		var ud = w.data.units[id]
		if EXEMPT_TAGS.any(func(t: String) -> bool: return ud.has_tag(t)):
			continue
		check(ud.attack_damage > 0, "%s can attack" % id)


func test_idle_workers_do_not_start_fights() -> void:
	var w := _world()
	var a := w.spawn_unit("ant_worker", 0, H.at(10, 10))
	var b := w.spawn_unit("ant_worker", 1, H.at(11.5, 10))
	w.run(60)
	check(a.attack_target < 0 and b.attack_target < 0, "neither idle worker picks a fight")
	check(a.hp == w.data.units["ant_worker"].hp, "no damage taken")


func test_idle_worker_fights_back_but_does_not_chase() -> void:
	var w := _world()
	var worker := w.spawn_unit("ant_worker", 0, H.at(10, 10))
	var soldier := w.spawn_unit("ant_soldier", 1, H.at(11.5, 10))
	w.issue(Command.attack(0, 1, [soldier.id] as Array[int], worker.id))
	var answered := false
	for i in 80:
		w.step()
		answered = answered or worker.attack_target == soldier.id
	check(answered, "the worker answers its attacker")
	# The attacker walks away: the worker must not follow it across the map.
	w.issue(Command.move(w.tick, 1, [soldier.id] as Array[int], H.at(40, 10)))
	var start := worker.position
	w.run(200)
	if worker.alive:
		check(worker.position.distance_to(start) < 6000.0, "no long chase (%d)" % worker.position.distance_to(start))


func test_healers_take_attack_orders() -> void:
	var w := _world()
	var nurse := w.spawn_unit("ant_nurse", 0, H.at(10, 10))
	var foe := w.spawn_unit("ant_worker", 1, H.at(11.5, 10))
	w.issue(Command.attack(0, 0, [nurse.id] as Array[int], foe.id))
	w.step()
	check_eq(nurse.order, Entity.Order.ATTACK, "an explicit attack order is accepted")
