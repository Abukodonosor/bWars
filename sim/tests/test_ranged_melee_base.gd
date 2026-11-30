## Shared fixtures for the melee vs ranged suites (test_ranged_melee.gd and
## test_ranged_melee_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")


## Open ground, no buildings (so the match never ends by itself).
func _world() -> World:
	return World.new(H.fixture_data(), 1, 2)


## Steps `n` ticks and returns every event emitted, in order.
func _run(w: World, n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in n:
		w.step()
		out.append_array(w.events)
	return out


func _of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func _hold(e: Entity) -> Entity:
	e.speed = 0
	return e
