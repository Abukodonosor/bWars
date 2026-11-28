## One pass over the world, sorted the way the bot's managers need it: own
## workers, fighters, heroes and buildings, plus the hostiles the bot can see
## (enemy players and neutral creeps) bucketed on a coarse grid so "who is near
## this point" never scans every entity. Rebuilt at most once per tick.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const AiData = preload("ai_data.gd")

## Hostile bucket size (fixed-point): 8 world units.
const BUCKET := 8 * Fixed.SCALE

var tick := -1
## Own units that can take orders now (not mutating, not in a tunnel).
var workers: Array[Entity] = []
var fighters: Array[Entity] = []
var heroes: Array[Entity] = []
## Own units inside buildings mutating (counted for composition, not commandable).
var mutating: Array[Entity] = []
## Own buildings: finished and under construction.
var buildings: Array[Entity] = []
var sites: Array[Entity] = []
## type id -> count of own finished buildings / all own buildings.
var finished_count: Dictionary = {}
var building_count: Dictionary = {}
## Unit type -> own count (mutating units count as what they become).
var unit_count: Dictionary = {}
## Visible hostiles.
var enemies: Array[Entity] = []
var enemy_buildings: Array[Entity] = []
var creeps: Array[Entity] = []
var resources: Array[Entity] = []
var supply_used := 0
var supply_cap := 0
## Role per own unit id (cached per type).
var role: Dictionary = {}

var _buckets: Dictionary = {}
var _role_by_type: Dictionary = {}


func build(world, player: int, perception) -> void:
	tick = world.tick
	workers.clear()
	fighters.clear()
	heroes.clear()
	mutating.clear()
	buildings.clear()
	sites.clear()
	finished_count.clear()
	building_count.clear()
	unit_count.clear()
	enemies.clear()
	enemy_buildings.clear()
	creeps.clear()
	resources.clear()
	role.clear()
	_buckets.clear()
	supply_used = 0
	supply_cap = 0
	var data: GameData = world.data
	for e: Entity in world.entities():
		if not e.alive:
			continue
		if e.kind == Entity.Kind.RESOURCE:
			resources.append(e)
			continue
		if e.owner == player:
			if e.kind == Entity.Kind.BUILDING:
				buildings.append(e)
				building_count[e.type_id] = int(building_count.get(e.type_id, 0)) + 1
				if e.constructing:
					sites.append(e)
				else:
					finished_count[e.type_id] = int(finished_count.get(e.type_id, 0)) + 1
					supply_cap += (data.buildings[e.type_id] as GameData.BuildingDef).supply
				for u: String in e.production:
					supply_used += (data.units[u] as GameData.UnitDef).supply
				continue
			var t := e.type_id
			if e.mutating:
				# What it becomes: the sim's own record (evolution steps are not
				# all in data.mutations), else the plain mutation's target.
				var to: Variant = e.get("mutation_to")
				if to != null and not str(to).is_empty():
					t = str(to)
				elif data.mutations.has(e.mutation_id):
					t = (data.mutations[e.mutation_id] as GameData.MutationDef).to_unit
			var ud: GameData.UnitDef = data.units[t]
			supply_used += ud.supply
			unit_count[t] = int(unit_count.get(t, 0)) + 1
			if e.mutating:
				mutating.append(e)
				continue
			# In a tunnel or burrowed: takes no ordinary orders right now.
			if e.in_tunnel or e.burrowed:
				continue
			var r := role_of_type(data, t)
			role[e.id] = r
			if r == "worker":
				workers.append(e)
			elif r == "hero":
				heroes.append(e)
			elif r != "summon" or ud.attack_damage > 0:
				fighters.append(e)
			continue
		# Allies (lobby teams) are neither ours nor targets.
		if e.owner >= 0 and world.allied(e.owner, player):
			continue
		# Hostile: another player or a neutral creep, if the bot can see it.
		if e.hidden or (perception != null and not perception.sees_entity(e)):
			continue
		if e.kind == Entity.Kind.BUILDING:
			if e.owner >= 0:
				enemy_buildings.append(e)
				_bucket(e)
			continue
		if data.units[e.type_id].has_tag("invulnerable"):
			continue
		if e.owner < 0:
			creeps.append(e)
		else:
			enemies.append(e)
		_bucket(e)
	supply_cap = mini(supply_cap, world.max_supply)


func role_of_type(data: GameData, type_id: String) -> String:
	var r: Variant = _role_by_type.get(type_id)
	if r == null:
		r = AiData.role_of(data.units.get(type_id))
		_role_by_type[type_id] = r
	return r


func _bucket(e: Entity) -> void:
	var k := _key(e.position.x / BUCKET, e.position.y / BUCKET)
	var arr: Variant = _buckets.get(k)
	if arr == null:
		arr = []
		_buckets[k] = arr
	arr.append(e)


static func _key(bx: int, by: int) -> int:
	return (bx + 4096) * 8192 + (by + 4096)


## Visible hostiles (units and enemy buildings, creeps included unless
## `players_only`) whose centre is within `r` of `p`, appended to `out`.
func hostiles_near(p: Vector2i, r: int, out: Array, players_only := false, units_only := false) -> void:
	var bx0 := (p.x - r) / BUCKET - 1
	var bx1 := (p.x + r) / BUCKET + 1
	var by0 := (p.y - r) / BUCKET - 1
	var by1 := (p.y + r) / BUCKET + 1
	for bx in range(bx0, bx1 + 1):
		for by in range(by0, by1 + 1):
			var arr: Variant = _buckets.get(_key(bx, by))
			if arr == null:
				continue
			for e: Entity in arr:
				if players_only and e.owner < 0:
					continue
				if units_only and e.kind != Entity.Kind.UNIT:
					continue
				if Fixed.dist(p, e.position) <= r:
					out.append(e)


## Main base position: the oldest own drop-off building, else `fallback`.
func main_base(world, fallback: Vector2i) -> Vector2i:
	for b in buildings:
		if not b.constructing and (world.data.buildings[b.type_id] as GameData.BuildingDef).has_tag("townhall"):
			return b.position
	for b in buildings:
		if not b.constructing and (world.data.buildings[b.type_id] as GameData.BuildingDef).is_dropoff():
			return b.position
	return fallback


## Own finished drop-offs (town halls and feeders).
func dropoffs(world) -> Array[Entity]:
	var out: Array[Entity] = []
	for b in buildings:
		if not b.constructing and (world.data.buildings[b.type_id] as GameData.BuildingDef).is_dropoff():
			out.append(b)
	return out


## Own finished town halls (bases).
func townhalls(world) -> Array[Entity]:
	var out: Array[Entity] = []
	for b in buildings:
		if (world.data.buildings[b.type_id] as GameData.BuildingDef).has_tag("townhall"):
			out.append(b)
	return out
