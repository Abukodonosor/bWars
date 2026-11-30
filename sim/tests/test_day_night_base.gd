## Shared fixtures for the day/night suites (test_day_night.gd and
## test_day_night_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const DayNight = preload("res://sim/day_night.gd")
const Balance = preload("res://sim/balance.gd")

## 10 s day (2 s dusk), 6 s night (2 s dawn): 320 ticks a cycle.
const SHORT := {"day_seconds": 10, "night_seconds": 6, "twilight_seconds": 2, "start_seconds": 0}
const TR := Fixed.TICK_RATE


func _world(settings: Dictionary = SHORT) -> World:
	var w := World.new(H.fixture_data(), 1, 2)
	w.day_night.configure(settings)
	return w


## [{type, tick}] of phase events over `n` ticks.
func _phase_events(w: World, n: int) -> Array:
	var out := []
	for i in n:
		w.step()
		for ev in w.events:
			if ev["type"].ends_with("_begins"):
				out.append([ev["type"], ev["tick"]])
	return out
