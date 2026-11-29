## Carry: flyers lift allied ground bugs, fly them and drop them (docs/COMBOS.md).
## - Ability effects: "load" (target an allied ground unit in range: it is
##   lifted), "unload" (target a point: after "delay" s every passenger lands
##   there, stunned for "duration" s when set), "carry" (passive marker on
##   the carrier: "count" = capacity in slots; without it the carrier's size
##   tag decides: small 1, medium 2, large 3, untagged 2).
## - A passenger costs slots by its own size tag (small 1, medium 2, large 3,
##   untagged 1); capital, super and massive bugs cannot be lifted.
## - A passenger is hidden (off the ground layer, untargetable), rides at the
##   carrier's position and does nothing except abilities flagged
##   "cast_from_carrier". The carrier dying drops everyone where it fell.
## Events: unit_loaded {id, carrier}, unload_started {carrier, pos, ticks},
## unit_unloaded {id, carrier, pos}, carry_dropped {carrier} (carrier died).
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const AbilityState = preload("ability_state.gd")

const SIZE_SLOTS := {"small": 1, "medium": 2, "large": 3}
const UNLIFTABLE: Array[String] = ["capital", "super", "massive", "structure"]
const DEFAULT_CAPACITY := 2

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Carrier id -> passenger ids (load order).
var _held := {}
## Passenger id -> carrier id.
var _rider := {}
## Carrier id -> [tick the drop happens, point, stun ticks].
var _drops := {}


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


func is_carried(u: Entity) -> bool:
	return _rider.has(u.id)


func carrier_of(u: Entity) -> int:
	return int(_rider.get(u.id, -1))


func passengers(carrier: Entity) -> Array:
	return (_held.get(carrier.id, []) as Array).duplicate()


func _def(e: Entity) -> GameData.UnitDef:
	return world.data.units[e.type_id]


## Slots the carrier has (its "carry" effect count, else its size tag); 0 = not a carrier.
func capacity(c: Entity) -> int:
	var found := false
	for ab: String in world.abilities.abilities_of(c):
		var a: GameData.AbilityDef = world.abilities.def(ab)
		if a == null:
			continue
		for f in a.effects:
			if f.type == "carry":
				return clampi(f.count, 1, 3)
			if f.type == "load":
				found = true
	if not found:
		return 0
	for tag: String in SIZE_SLOTS:
		if _def(c).has_tag(tag):
			return SIZE_SLOTS[tag]
	return DEFAULT_CAPACITY


func slots_of(u: Entity) -> int:
	for tag: String in SIZE_SLOTS:
		if _def(u).has_tag(tag):
			return SIZE_SLOTS[tag]
	return 1


func used(c: Entity) -> int:
	var n := 0
	for id: int in _held.get(c.id, []):
		var p: Entity = world.get_entity(id)
		if p != null:
			n += slots_of(p)
	return n


## Why `c` cannot lift `u` now ("" = it can).
func load_error(c: Entity, u: Entity) -> String:
	if c == null or u == null or not u.alive or not u.is_unit() or u == c:
		return "must target a unit"
	if not world.allied(c.owner, u.owner) or u.air or u.hidden or u.burrowed:
		return "must target an allied ground bug"
	for tag in UNLIFTABLE:
		if _def(u).has_tag(tag):
			return "too big to carry"
	if world.data.is_invulnerable_unit(u.type_id):
		return "cannot carry that"
	if used(c) + slots_of(u) > capacity(c):
		return "carrier is full"
	return ""


## From abilities._apply_effects ("load" effect).
func load_unit(c: Entity, u: Entity) -> bool:
	var why := load_error(c, u)
	if not why.is_empty():
		world._reject_unit(c, why)
		return false
	world.combat.cancel_windup(u)
	u.queue.clear()
	world._clear_order(u)
	u.hidden = true
	u.position = c.position
	if not _held.has(c.id):
		_held[c.id] = []
	_held[c.id].append(u.id)
	_rider[u.id] = c.id
	world._event("unit_loaded", {"id": u.id, "carrier": c.id})
	return true


## From abilities._apply_effects ("unload" effect): drop everyone at `at`.
func start_unload(c: Entity, at: Vector2i, delay: int, stun: int) -> void:
	if (_held.get(c.id, []) as Array).is_empty():
		return
	_drops[c.id] = [world.tick + maxi(0, delay), world.clamp_to_map(at), stun]
	world._event("unload_started", {"carrier": c.id, "pos": at, "ticks": delay})


## Runs every tick from abilities.tick: passengers follow, due drops land,
## dead carriers spill their load.
func tick() -> void:
	if _held.is_empty():
		return
	var ids := _held.keys()
	ids.sort()
	for cid: int in ids:
		var c: Entity = world.get_entity(cid)
		if c == null or not c.alive:
			var first: Entity = world.get_entity(_held[cid][0]) if not _held[cid].is_empty() else null
			var at: Vector2i = c.position if c != null else (first.position if first != null else Vector2i.ZERO)
			world._event("carry_dropped", {"carrier": cid})
			_drop_all(cid, at, 0)
			continue
		if _drops.has(cid) and int(_drops[cid][0]) <= world.tick:
			var row: Array = _drops[cid]
			_drop_all(cid, row[1], int(row[2]))
			continue
		for pid: int in _held[cid]:
			var p: Entity = world.get_entity(pid)
			if p != null:
				p.position = c.position


func _drop_all(cid: int, at: Vector2i, stun: int) -> void:
	_drops.erase(cid)
	for pid: int in _held.get(cid, []):
		_rider.erase(pid)
		var p: Entity = world.get_entity(pid)
		if p == null or not p.alive:
			continue
		p.hidden = false
		p.position = world.free_spot_for(p.type_id, at)
		if stun > 0:
			var b := AbilityState.Buff.new()
			b.key = "carry#landing"
			b.ability_id = "carry_drop"
			b.type = "stun"
			b.ticks_left = stun
			b.source_id = cid
			b.level = 1
			world.abilities._state(p).buffs.append(b)
		world._event("unit_unloaded", {"id": pid, "carrier": cid, "pos": p.position})
	_held.erase(cid)


## world._update_unit asks this first for riders: true = the rider is done
## this tick (only cast_from_carrier casts run).
func update_rider(u: Entity) -> bool:
	if not _rider.has(u.id):
		return false
	if u.order == Entity.Order.CAST:
		var a: GameData.AbilityDef = world.abilities.def(u.ability_id)
		if a != null and a.cast_from_carrier:
			return false
	if u.order != Entity.Order.IDLE:
		u.queue.clear()
		world._clear_order(u)
	return true


func hash_into(h) -> void:
	var ids := _held.keys()
	ids.sort()
	h.add_int(ids.size())
	for cid: int in ids:
		h.add_int(cid)
		for pid: int in _held[cid]:
			h.add_int(pid)
	var dk := _drops.keys()
	dk.sort()
	h.add_int(dk.size())
	for cid: int in dk:
		h.add_int(cid)
		h.add_int(int(_drops[cid][0]))
