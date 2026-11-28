## Shared fixtures and scenarios for sim tests.
extends RefCounted

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Rules = preload("res://sim/rules.gd")

const FIXTURES := "res://sim/tests/fixtures"
const INVALID_FIXTURES := "res://sim/tests/fixtures_invalid"
## Evolution fixtures (traits, aspects, super form), layered on top of FIXTURES.
const EVOLUTION_FIXTURES := "res://sim/tests/fixtures_evolution"
## Fusion buildings, layered on the evolution fixtures (test_fusion only, so
## the evolution tree tests keep their own fixed tree).
const FUSION_FIXTURES := "res://sim/tests/fixtures_fusion"
## Hero / ability fixtures, layered on top of FIXTURES.
const HERO_FIXTURES := "res://sim/tests/fixtures_heroes"


static func fixture_data() -> GameData:
	var data := DataLoader.load_dir(ProjectSettings.globalize_path(FIXTURES))
	assert(data.is_valid(), "fixtures invalid: %s" % [data.errors])
	return data


static func hero_data() -> GameData:
	var data := DataLoader.load_dirs([ProjectSettings.globalize_path(FIXTURES), ProjectSettings.globalize_path(HERO_FIXTURES)])
	assert(data.is_valid(), "hero fixtures invalid: %s" % [data.errors])
	return data


static func evolution_data(fusion := false) -> GameData:
	var dirs := [ProjectSettings.globalize_path(FIXTURES), ProjectSettings.globalize_path(EVOLUTION_FIXTURES)]
	if fusion:
		dirs.append(ProjectSettings.globalize_path(FUSION_FIXTURES))
	var data := DataLoader.load_dirs(dirs)
	assert(data.is_valid(), "evolution fixtures invalid: %s" % [data.errors])
	return data


## The make_world layout on evolution data, plus a Venom Nest, a Caste
## Chamber (1 slot) and a Spire for player 0, and plenty of resources.
static func evolution_world(seed_value: int = 1, fusion := false) -> World:
	var w := World.new(evolution_data(fusion), seed_value, 2)
	for p in 2:
		var ox := 0.0 if p == 0 else 60.0
		w.spawn_building("ant_hive", p, at(ox, 0))
		w.spawn_building("chitin_forge", p, at(ox + 8, 0))
		for i in 4:
			w.spawn_unit("ant_worker", p, at(ox - 3 + i * 2, 4))
	w.spawn_building("evo_venom_nest", 0, at(-8, 0))
	w.spawn_building("evo_caste_chamber", 0, at(0, -10))
	w.spawn_building("evo_spire", 0, at(8, -10))
	rich(w, 0)
	return w


## Open ground, no bases: player 0 and 1 with plenty of resources.
static func hero_world(seed_value: int = 1) -> World:
	var w := World.new(hero_data(), seed_value, 2)
	rich(w, 0)
	rich(w, 1)
	return w


## Steps until the event type appears; returns the event or {} after `limit` ticks.
static func step_until(w: World, type: String, limit: int = 600) -> Dictionary:
	for i in limit:
		w.step()
		for ev in w.events:
			if ev["type"] == type:
				return ev
	return {}


static func events_of(w: World, type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ev in w.events:
		if ev["type"] == type:
			out.append(ev)
	return out


## World units -> fixed-point position.
static func at(x: float, y: float) -> Vector2i:
	return Vector2i(Fixed.from_float(x), Fixed.from_float(y))


## Gives a player plenty of everything so tests can focus on one rule.
static func rich(w: World, player: int) -> void:
	w.add_resources(player, {"food": 5000, "minerals": 5000})


## Two-player base layout used by gameplay tests: per player a hive, a forge,
## workers, and a food and a minerals node.
static func make_world(seed_value: int) -> World:
	var w := World.new(fixture_data(), seed_value, 2)
	for p in 2:
		var ox := 0.0 if p == 0 else 60.0
		w.spawn_building("ant_hive", p, at(ox, 0))
		w.spawn_building("chitin_forge", p, at(ox + 8, 0))
		for i in 4:
			w.spawn_unit("ant_worker", p, at(ox - 3 + i * 2, 4))
		w.spawn_resource("food", 500, at(ox - 6, 10))
		w.spawn_resource("minerals", 500, at(ox + 6, 10))
	return w


## Ids of live entities matching owner and type, in id order.
static func ids_of(w: World, owner: int, type_id: String) -> Array[int]:
	var out: Array[int] = []
	for e in w.entities():
		if e.alive and e.owner == owner and e.type_id == type_id:
			out.append(e.id)
	return out


static func first_id(w: World, owner: int, type_id: String) -> int:
	var ids := ids_of(w, owner, type_id)
	return ids[0] if not ids.is_empty() else -1


## Steps until an event of `type` is emitted. Returns the tick it happened on,
## or -1 after `limit` ticks.
static func run_until_event(w: World, type: String, limit: int = 2000) -> int:
	for i in limit:
		var t := w.tick
		w.step()
		for ev in w.events:
			if ev["type"] == type:
				return t
	return -1


static func has_event(w: World, type: String) -> bool:
	for ev in w.events:
		if ev["type"] == type:
			return true
	return false


## Turns on match rules a test needs: stage 1 defaults leave fog, day/night,
## raids and loot off, so a test of one of them opts in (e.g. {"loot": true}).
static func with_rules(w: World, block: Dictionary) -> World:
	w.set_rules(Rules.from_dict(block))
	return w
