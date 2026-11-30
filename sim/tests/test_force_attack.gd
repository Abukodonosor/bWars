## Force attack (sim/force_attack.gd, docs/FORCE_ATTACK.md): friendlies only
## with force, never by auto-acquire, no credit for friendly kills.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Rules = preload("res://sim/rules.gd")


func _world(block: Dictionary = {}) -> World:
	var w := World.new(H.fixture_data(), 1, 3)
	w.set_rules(Rules.from_dict(block))
	w.set_teams([0, 0, 1])
	return w


func test_friendly_needs_force() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var mate := w.spawn_unit("ant_worker", 0, H.at(1.5, 0))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], mate.id))
	w.step()
	check(H.has_event(w, "rejected"), "no force: rejected")
	check(w.can_attack(s, mate) == false, "is_hostile stays the default filter")
	w.issue(Command.attack(w.tick, 0, [s.id] as Array[int], mate.id, false, true))
	var ev := H.step_until(w, "died", 20 * 30)
	check_eq(int(ev.get("id", -1)), mate.id, "forced: the own worker dies")
	check_eq(int(ev.get("killer", 0)), -1, "no credit for a friendly kill")
	check(bool(ev.get("friendly_fire", false)), "flagged friendly fire")


func test_never_auto_acquired() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var mate := w.spawn_unit("ant_worker", 0, H.at(1.5, 0))
	w.run(60)
	check_eq(mate.hp, w.max_hp(mate), "idle soldiers never pick friendlies")
	w.issue(Command.attack_move(w.tick, 0, [s.id] as Array[int], H.at(4, 0)))
	w.run(60)
	check_eq(mate.hp, w.max_hp(mate), "attack-move never picks friendlies")


func test_allies_need_the_option() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var ally := w.spawn_unit("ant_worker", 1, H.at(1.5, 0))
	check(not w.force_attack.can_force_attack(s, ally, true), "ally: option off")
	check(w.force_attack.can_force_attack(s, s, false) == false, "never self, never without force")
	var w2 := _world({"allow_ally_attack": true})
	var s2 := w2.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var ally2 := w2.spawn_unit("ant_worker", 1, H.at(1.5, 0))
	check(w2.force_attack.can_force_attack(s2, ally2, true), "ally: option on")
	var enemy := w2.spawn_unit("ant_worker", 2, H.at(3, 0))
	check(not w2.force_attack.can_force_attack(s2, enemy, true), "enemies use the normal attack")


func test_other_order_ends_it() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var mate := w.spawn_unit("ant_worker", 0, H.at(6, 0))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], mate.id, false, true))
	w.run(3)
	check(w.can_attack(s, mate), "forced pair allowed while the order runs")
	w.issue(Command.move(w.tick, 0, [s.id] as Array[int], H.at(-6, 0)))
	w.run(2)
	check(not w.can_attack(s, mate), "a new order ends it")
	w.run(20)
	check(w.force_attack.forced.is_empty(), "pruned")


func test_command_round_trip() -> void:
	var c = Command.attack(5, 0, [1, 2] as Array[int], 9, false, true)
	check(Command.from_dict(c.to_dict()).force, "force survives serialisation")
	check(not Command.from_dict(Command.attack(5, 0, [1] as Array[int], 9).to_dict()).force, "default off")
