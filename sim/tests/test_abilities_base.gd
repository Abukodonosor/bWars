## Shared fixtures for the abilities suites (test_abilities.gd and
## test_abilities_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")

const QUEEN := "hero_test_queen"


## A queen with `ranks` learned (ability -> rank) at the level that allows them.
func _queen(w: World, ranks: Dictionary = {}, level_xp: int = 1000) -> Entity:
	var q := w.spawn_unit(QUEEN, 0, H.at(0, 0))
	w.heroes.add_xp(q, level_xp)
	var r = w.heroes.record_of(q)
	r.points = 99
	for ab: String in ranks:
		for i in ranks[ab]:
			w.heroes.learn(q, ab)
	return q


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


func _rejected(w: World, reason: String) -> bool:
	return H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == reason)
