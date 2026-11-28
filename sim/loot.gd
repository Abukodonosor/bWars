## Loot (docs/LOOT.md): kills, cleared camps and caches drop pickups on the
## ground; a player unit that walks over one (or is sent to it with a
## right-click) consumes it on the spot. No inventory, no slots: meat heals
## over time and feeds the colony, poison charges the next attacks with
## venom, essence gives hero XP (or evolution XP to other units), nectar
## mana, resin armor, spores speed, crystals minerals.
##
## Effects ride on the existing systems: buffs are the pickup's hidden
## ability applied through abilities._apply_effects (derived stats, stacking,
## anti-sustain healing), XP goes through heroes.add_xp.
##
## Pickups are not entities: no footprint for pathing, no collision, not
## selectable or targetable (like projectiles), with their own id sequence.
## Deterministic: drops roll on the world rng in event order, everything is
## iterated in id order and hashed. Queries never change state.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const LootDefs = preload("loot_defs.gd")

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

## Command.pickup: the first unit that can use it walks over and consumes it.
func apply_command(cmd) -> void:
	var g := pickup(cmd.target_id)
	if g == null:
		world._reject(cmd, "nothing to pick up there")
		return
	var p := def(g.type)
	for u: Entity in world._commandable_units(cmd):
		if not _eligible(u, p):
			continue
		if _reaches(u, g, p):
			_consume(g, u)
			return
		var q := Entity.QueuedOrder.new()
		q.order = Entity.Order.MOVE
		q.target_pos = g.position
		u.queue.clear()
		world._start_order(u, q)
		_intents[u.id] = {"pickup": g.id, "pos": g.position}
		return
	world._reject(cmd, "heroes only" if p.heroes_only else "these units cannot use that")


# --- Per tick (after abilities.tick: this tick's deaths and hits are known) ---

func tick() -> void:
	_scan_events()
	_count_down()
	_collect()


## Deaths drop loot; hits by venom-charged attackers poison their target.
func _scan_events() -> void:
	for ev: Dictionary in world.events.duplicate():
		match ev["type"]:
			"died":
				_on_death(ev)
			"damaged":
				if not ev["splash"] and _venom.has(ev["attacker"]):
					_venom_hit(ev)


func _on_death(ev: Dictionary) -> void:
	var id: int = ev["id"]
	_intents.erase(id)
	_venom.erase(id)
	_evo_xp.erase(id)
	if ev["kind"] != Entity.Kind.UNIT:
		return
	var killer: Entity = world._by_id.get(ev["killer"])
	# Only kills by another player's units drop loot (no loot from own or
	# expired units, or from creeps killing players).
	if killer == null or killer.owner < 0 or world.allied(killer.owner, int(ev["owner"])):
		return
	var table := table_for_unit(ev["type_id"])
	if not table.is_empty():
		_roll(world.data.loot_tables[table], ev["pos"], ev["type_id"])


func _venom_hit(ev: Dictionary) -> void:
	var u: Entity = world.get_entity(ev["attacker"])
	var t: Entity = world.get_entity(ev["id"])
	if u == null or t == null or not t.is_unit():
		return
	var v: Dictionary = _venom[u.id]
	var p := def(v["type"])
	world.abilities._apply_effects(u, world.data.abilities[p.ability], 1, t, t.position, false)
	v["hits"] -= 1
	world._event("venom_hit", {"id": u.id, "target": t.id, "pickup_type": p.id, "hits": v["hits"]})
	if v["hits"] <= 0:
		_venom.erase(u.id)
		world._event("venom_ended", {"id": u.id, "pickup_type": p.id, "reason": "spent"})


func _count_down() -> void:
	var ids := _venom.keys()
	ids.sort()
	for id: int in ids:
		var v: Dictionary = _venom[id]
		v["ticks"] -= 1
		if v["ticks"] <= 0:
			_venom.erase(id)
			world._event("venom_ended", {"id": id, "pickup_type": v["type"], "reason": "expired"})
	var kept: Array[GroundPickup] = []
	for g in _ground:
		g.ticks_left -= 1
		if g.ticks_left > 0:
			kept.append(g)
		else:
			world._event("pickup_expired", {"pickup": g.id, "pickup_type": g.type, "pos": g.position})
	_ground = kept


## Every pickup goes to the unit sent for it, else the best eligible unit
## whose body is within its magnet radius: preferred units first (heroes
## below max level for essence, wounded units for meat), then the nearest,
## then the lowest id.
func _collect() -> void:
	var ids := _intents.keys()
	ids.sort()
	var sent := {}
	for id: int in ids:
		var u: Entity = world.get_entity(id)
		var it: Dictionary = _intents[id]
		var g := pickup(it["pickup"])
		if u == null or g == null:
			_intents.erase(id)
		elif _reaches(u, g, def(g.type)):
			if not sent.has(g.id):
				sent[g.id] = u
		elif u.order != Entity.Order.MOVE or u.target_pos != it["pos"]:
			# A new order replaced the walk.
			_intents.erase(id)
	for g in _ground.duplicate():
		var p := def(g.type)
		var u: Entity = sent.get(g.id)
		if u != null and _reaches(u, g, p) and _eligible(u, p):
			_intents.erase(u.id)
			world._clear_order(u)
			_consume(g, u)
			continue
		u = _best_picker(g, p)
		if u != null:
			_consume(g, u)


func _best_picker(g: GroundPickup, p: LootDefs.PickupDef) -> Entity:
	_near.clear()
	world.units_near(g.position, p.magnet, _near)
	var best: Entity = null
	var best_key := Vector3i.ZERO
	for u: Entity in _near:
		if not _eligible(u, p) or not _reaches(u, g, p):
			continue
		var key := Vector3i(0 if _preferred(u, p) else 1, Fixed.dist(u.position, g.position) - u.radius, u.id)
		if best == null or key < best_key:
			best = u
			best_key = key
	return best


func _preferred(u: Entity, p: LootDefs.PickupDef) -> bool:
	match p.kind:
		"xp":
			var r = world.heroes.record_of(u)
			return r != null and r.level < world.heroes.def_of(r).max_level
		"meat":
			return u.hp < world.max_hp(u)
	return false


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


func _reaches(u: Entity, g: GroundPickup, p: LootDefs.PickupDef) -> bool:
	return Fixed.dist(u.position, g.position) <= u.radius + p.magnet


func _consume(g: GroundPickup, u: Entity) -> void:
	var p := def(g.type)
	_ground.erase(g)
	match p.kind:
		"meat", "resin", "spore":
			world.abilities._apply_effects(u, world.data.abilities[p.ability], 1, u, u.position, false)
			if p.food > 0:
				world.add_resources(u.owner, {"food": p.food})
		"poison":
			_charge_venom(u, p)
		"xp":
			if world.heroes.is_hero(u):
				world.heroes.add_xp(u, p.amount_int)
			else:
				_evo_xp[u.id] = int(_evo_xp.get(u.id, 0)) + p.amount_int
				world._event("evolution_xp", {"id": u.id, "player": u.owner, "amount": p.amount_int,
					"total": _evo_xp[u.id]})
		"nectar":
			var s = world.abilities._state(u)
			s.mana_milli = mini(world.abilities.max_mana(u) * 1000, s.mana_milli + p.amount_int * 1000)
		"crystal":
			world.add_resources(u.owner, {"minerals": p.amount_int})
	world._event("pickup_consumed", {"pickup": g.id, "pickup_type": p.id, "kind": p.kind, "unit": u.id,
		"player": u.owner, "pos": g.position, "amount": p.amount_int})


## One venom charge per unit: the same poison adds hits (up to max_hits) and
## refreshes the time; a different one replaces it when at least as strong,
## otherwise only refreshes the time.
func _charge_venom(u: Entity, p: LootDefs.PickupDef) -> void:
	var v: Dictionary = _venom.get(u.id, {})
	if v.is_empty() or (v["type"] != p.id and p.amount_int >= def(v["type"]).amount_int):
		_venom[u.id] = {"type": p.id, "hits": p.hits, "ticks": p.duration_ticks}
	elif v["type"] == p.id:
		v["hits"] = mini(p.max_hits, int(v["hits"]) + p.hits)
		v["ticks"] = maxi(int(v["ticks"]), p.duration_ticks)
	else:
		v["ticks"] = maxi(int(v["ticks"]), p.duration_ticks)
	var now: Dictionary = _venom[u.id]
	world._event("venom_charged", {"id": u.id, "pickup_type": now["type"], "hits": now["hits"], "ticks": now["ticks"]})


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


func hash_into(h) -> void:
	h.add_int(_next_id)
	h.add_int(_ground.size())
	for g in _ground:
		g.hash_into(h)
	var ids := _intents.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_int(_intents[id]["pickup"])
		h.add_vec(_intents[id]["pos"])
	ids = _venom.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_str(_venom[id]["type"])
		h.add_int(_venom[id]["hits"])
		h.add_int(_venom[id]["ticks"])
	ids = _evo_xp.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_int(_evo_xp[id])
