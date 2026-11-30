## Loot, first layer (sim/loot.gd extends it): state, the GroundPickup
## record, lookups, and rolling tables and spawning drops.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Command = preload("../command.gd")
const LootDefs = preload("../loot_defs.gd")

## Several pickups from one death spread on rings this far apart.
const DROP_SPACING := Fixed.SCALE * 3 / 5


## A pickup lying on the ground.
class GroundPickup:
	var id: int
	## Pickup definition id (data/loot).
	var type: String
	var position := Vector2i.ZERO
	## Ticks until it rots away.
	var ticks_left: int = 0
	## What dropped it: a unit type id, "camp:x", "cache:x", "map".
	var source: String = ""

	func hash_into(h) -> void:
		h.add_int(id)
		h.add_str(type)
		h.add_vec(position)
		h.add_int(ticks_left)
		h.add_str(source)


## The World (untyped: world.gd preloads this file). Weak, like combat.gd.
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef
var _ground: Array[GroundPickup] = []
var _next_id := 1
## Unit id -> {"pickup": id, "pos"}: walking to a pickup after a right-click.
var _intents: Dictionary = {}
## Unit id -> {"type": poison pickup id, "hits", "ticks"}: venom-charged attacks.
var _venom: Dictionary = {}
## Unit id -> evolution XP banked from essence (non-hero units).
var _evo_xp: Dictionary = {}
var _near: Array = []


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


# --- Queries (client and tests; never change state) ---

func def(type: String) -> LootDefs.PickupDef:
	return world.data.pickups.get(type)


## Pickups on the ground, in id order. Treat as read-only.
func pickups() -> Array[GroundPickup]:
	return _ground


func pickup(id: int) -> GroundPickup:
	for g in _ground:
		if g.id == id:
			return g
	return null


func tooltip(type: String) -> String:
	var p := def(type)
	return LootDefs.tooltip(p) if p != null else ""


## Whether `u` may consume a `type` pickup at all (cursor hint).
func can_pick(u: Entity, type: String) -> bool:
	var p := def(type)
	return p != null and _eligible(u, p)


## {"type", "hits", "ticks"} of the unit's venom charge, or {}.
func venom_of(e: Entity) -> Dictionary:
	return (_venom.get(e.id, {}) as Dictionary).duplicate() if e != null else {}


## Evolution XP a non-hero unit has banked from essence pickups (the hook
## for unit evolution, docs/LOOT.md).
func evolution_xp(e: Entity) -> int:
	return int(_evo_xp.get(e.id, 0)) if e != null else 0


## The table a death of `type_id` rolls ("" = none): the unit id wins, then
## the highest priority table matching one of its tags or its tier.
func table_for_unit(type_id: String) -> String:
	var ud: GameData.UnitDef = world.data.units.get(type_id)
	if ud == null:
		return ""
	var best: LootDefs.LootTableDef = null
	for t: LootDefs.LootTableDef in _tables():
		if t.matchers.has(type_id):
			return t.id
		var hit := t.matchers.has("tier:%d" % ud.tier)
		for tag in ud.tags:
			hit = hit or t.matchers.has("tag:" + tag)
		if hit and (best == null or t.priority > best.priority):
			best = t
	return best.id if best != null else ""


# --- Hooks ---

## world.spawn_pickup: one pickup on the ground. Returns its id, or -1 for an
## unknown type (map and drop data are external input).
func spawn(type: String, pos: Vector2i, source: String = "map") -> int:
	var p := def(type)
	if p == null:
		return -1
	var g := GroundPickup.new()
	g.id = _next_id
	_next_id += 1
	g.type = type
	g.position = pos
	g.ticks_left = p.despawn_ticks
	g.source = source
	_ground.append(g)
	world._event("pickup_dropped", {"pickup": g.id, "pickup_type": type, "kind": p.kind, "pos": pos, "source": source,
		"ticks": g.ticks_left})
	return g.id


## world.drop_loot: rolls a loot table (by id, or by matcher such as
## "camp:hard" or "cache:small") at `pos`. Returns the new pickup ids.
func drop(table_or_matcher: String, pos: Vector2i, source: String = "") -> Array[int]:
	var t: LootDefs.LootTableDef = world.data.loot_tables.get(table_or_matcher)
	if t == null:
		for cand: LootDefs.LootTableDef in _tables():
			if cand.matchers.has(table_or_matcher):
				t = cand
				break
	if t == null:
		return [] as Array[int]
	return _roll(t, pos, source if not source.is_empty() else table_or_matcher)


# --- Commands ---

func _eligible(u: Entity, p: LootDefs.PickupDef) -> bool:
	if u == null or not u.alive or not u.is_unit() or u.owner < 0 or u.hidden or u.burrowed or u.in_tunnel:
		return false
	var hero: bool = world.heroes.is_hero(u)
	if p.heroes_only and not hero:
		return false
	match p.kind:
		"nectar":
			return world.abilities.max_mana(u) > 0
		"poison":
			return (world.data.units[u.type_id] as GameData.UnitDef).attack_damage > 0
	return true


func _roll(t: LootDefs.LootTableDef, pos: Vector2i, source: String) -> Array[int]:
	var types: Array[String] = []
	for e: Dictionary in t.drops:
		if world.rng.range_int(1, 100) <= int(e["chance"]):
			for k in int(e["count"]):
				types.append(e["pickup"])
	if t.pool_rolls > 0 and not t.pool.is_empty():
		var total := t.nothing_weight
		for e: Dictionary in t.pool:
			total += int(e["weight"])
		for r in t.pool_rolls:
			var pick: int = world.rng.range_int(1, total)
			for e: Dictionary in t.pool:
				pick -= int(e["weight"])
				if pick <= 0:
					types.append(e["pickup"])
					break
	var ids: Array[int] = []
	for i in types.size():
		ids.append(spawn(types[i], pos + _ring(i), source))
	return ids


## Loot tables in id order (deterministic matching).
func _tables() -> Array:
	var keys: Array = world.data.loot_tables.keys()
	keys.sort()
	return keys.map(func(k: String) -> LootDefs.LootTableDef: return world.data.loot_tables[k])


static func _ring(k: int) -> Vector2i:
	if k == 0:
		return Vector2i.ZERO
	const DIRS: Array[Vector2i] = [Vector2i(1000, 0), Vector2i(0, 1000), Vector2i(-1000, 0), Vector2i(0, -1000),
		Vector2i(707, 707), Vector2i(-707, 707), Vector2i(-707, -707), Vector2i(707, -707)]
	var ring := 1 + (k - 1) / 8
	return DIRS[(k - 1) % 8] * DROP_SPACING * ring / 1000
