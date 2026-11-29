## The built-in demo base for game.gd (no map, or --demo): a flat square
## with both factions' starts, their worker mutation buildings and resources.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const MapData = preload("res://sim/map_data.gd")

const RESOURCE_AMOUNT := 1500

## The match (game.gd).
var g: Node3D

var world: World:
	get: return g.world
	set(value): g.world = value
var opts: Dictionary:
	get: return g.opts
var map: MapData:
	get: return g.map
	set(value): g.map = value
var camera_rig: Node3D:
	get: return g.camera_rig


func _init(game: Node3D) -> void:
	g = game


func _setup_demo_world(data: GameData) -> void:
	map = null
	EntityViews.height_at = Callable()
	world = World.new(data, int(opts["seed"]), 2)
	world.set_rules(g.game_start._match_rules())
	_setup_match()
	camera_rig.bounds = Rect2(-Game.MAP_HALF, -Game.MAP_HALF, Game.MAP_HALF * 2, Game.MAP_HALF * 2)
	var half := Fixed.from_float(Game.MAP_HALF)
	world.map_bounds = Rect2i(-half, -half, half * 2, half * 2)


## Each player gets their faction's start block, resource fields, and (until
## building construction exists in M2) one of each building that mutates
## their worker, so the mutation economy can be played now.
func _setup_match() -> void:
	var faction_ids := world.data.factions.keys()
	faction_ids.sort()
	var picks: Array[String] = ["ants" if world.data.factions.has("ants") else faction_ids[0]]
	# Spiders stay the default opponent now that more factions (bees) sort before them.
	var second: String = "spiders" if world.data.factions.has("spiders") and picks[0] != "spiders" \
		else (faction_ids[1] if faction_ids.size() > 1 and faction_ids[1] != picks[0] else faction_ids[0])
	picks.append(second)
	for p in 2:
		var base := Game.BASES[p]
		world.spawn_faction_start(p, picks[p], _fp(base))
		var f: GameData.FactionDef = world.data.factions[picks[p]]
		var mutators: Array[String] = []
		for m: GameData.MutationDef in world.data.mutations.values():
			# Species-only buildings belong to a species pick, not the base faction.
			if m.from_unit == f.worker and not mutators.has(m.building) \
					and not world.data.species_only.has(m.building):
				mutators.append(m.building)
		mutators.sort()
		var side := 1.0 if p == 0 else -1.0
		for i in mutators.size():
			var offset := Vector2((i - (mutators.size() - 1) / 2.0) * 7.0, -8.0) * side
			world.spawn_building(mutators[i], p, _fp(base + offset))
		world.spawn_resource("food", RESOURCE_AMOUNT, _fp(base + Vector2(-12, 9) * side))
		world.spawn_resource("food", RESOURCE_AMOUNT, _fp(base + Vector2(-15, 2) * side))
		world.spawn_resource("minerals", RESOURCE_AMOUNT, _fp(base + Vector2(11, 10) * side))
		world.spawn_resource("minerals", RESOURCE_AMOUNT, _fp(base + Vector2(15, 3) * side))
	world.spawn_resource("minerals", RESOURCE_AMOUNT * 2, _fp(Vector2.ZERO))


static func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))
