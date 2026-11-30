## Shared fixtures for the loot suites (test_loot.gd and
## test_loot_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const LootDefs = preload("res://sim/loot_defs.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

const LOOT_FIXTURES := "res://sim/tests/fixtures_loot"


static func _data() -> GameData:
	var data := DataLoader.load_dirs([ProjectSettings.globalize_path(H.FIXTURES),
		ProjectSettings.globalize_path(H.HERO_FIXTURES), ProjectSettings.globalize_path(LOOT_FIXTURES)])
	assert(data.is_valid(), "loot fixtures invalid: %s" % [data.errors])
	return data


static func _world(seed_value: int = 1) -> World:
	var w := H.with_rules(World.new(_data(), seed_value, 2), {"loot": true})
	H.rich(w, 0)
	H.rich(w, 1)
	return w


func _consumed(w: World) -> Array[Dictionary]:
	return H.events_of(w, "pickup_consumed")


func _rejected(w: World, reason: String) -> bool:
	return H.events_of(w, "rejected").any(func(ev) -> bool: return ev["reason"] == reason)


## `killer` kills `victim` with a direct hit inside a step (events need a step).
func _kill(w: World, killer: Entity, victim: Entity) -> void:
	victim.hp = 1
	w.issue(Command.attack(w.tick, killer.owner, [killer.id] as Array[int], victim.id))
	H.step_until(w, "died", 200)
