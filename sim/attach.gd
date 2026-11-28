## Attach: a parasite latches onto an enemy or neutral bug and rides it
## (docs/PARASITES.md). Ability effect "attach" on a unit-target ability:
## {"dps", "food_pct", "slow", "weaken", "swell_every", "plague_every", "plague_dps"}.
## - The rider is hidden on its host: it cannot be hit (attacks must target
##   the host) and moves with it.
## - Once a second it drains `dps` HP from the host, heals itself by as much
##   and turns `food_pct` percent of it into food for its owner.
## - The host is slowed (`slow`, speed multiplier) and weakened (`weaken`,
##   damage multiplier) while anything rides it; the strongest rider counts.
## - Ticks swell: every `swell_every` HP drained gives a stack of damage and
##   armour (up to SWELL_MAX) that lasts SWELL_TICKS after the drop-off.
## - `plague_every` seconds the rider gives its host a plague stack.
## - Riders drop off when the host dies or hides (burrow, garrison,
##   mutation), when a cleanse hits the host, or on any order of their owner.
## Events: attach_started {id, host}, attach_ended {id, host, reason},
## attach_swelled {id, stacks}. Integer math, id-sorted walks: deterministic.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const AbilityState = preload("ability_state.gd")

const MAX_RIDERS := 4
const PULSE := Fixed.TICK_RATE
const SWELL_MAX := 5
const SWELL_TICKS := 30 * Fixed.TICK_RATE
## Host debuffs last this long and are refreshed every pulse.
const HOST_BUFF_TICKS := PULSE + 2

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Rider id -> Ride.
var _rides := {}
var _rule := GameData.EffectDef.new()


class Ride:
	var host: int
	var ability_id: String
	var drain: int
	var food_pct: int
	var slow: int
	var weaken: int
	var swell_every: int
	var plague_every: int
	var plague_dps: float
	var since: int
	var drained := 0
	var stacks := 0
	var food_acc := 0


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


## From abilities._apply_one: `src` latches onto `t`.
func cast(src: Entity, ability_id: String, f: GameData.EffectDef, t: Entity) -> void:
	latch(src, t, ability_id, f.params)


func latch(rider: Entity, host: Entity, ability_id: String, p: Dictionary) -> bool:
	if rider == null or host == null or not rider.alive or not host.alive or rider.hidden or rider.air:
		return false
	if not host.is_unit() or host.hidden or host.burrowed or _rides.has(rider.id) or _rides.has(host.id):
		return false
	if world.allied(rider.owner, host.owner) or world.data.is_invulnerable_unit(host.type_id):
		return false
	if riders_on(host.id) >= MAX_RIDERS:
		return false
	var r := Ride.new()
	r.host = host.id
	r.ability_id = ability_id
	r.drain = roundi(float(p.get("dps", 4.0)))
	r.food_pct = clampi(roundi(float(p.get("food_pct", 30.0))), 0, 100)
	r.slow = roundi(float(p.get("slow", 1.0)) * 100.0) - 100
	r.weaken = roundi(float(p.get("weaken", 1.0)) * 100.0) - 100
	r.swell_every = roundi(float(p.get("swell_every", 0.0)))
	r.plague_every = roundi(float(p.get("plague_every", 0.0)) * Fixed.TICK_RATE)
	r.plague_dps = float(p.get("plague_dps", 1.0))
	r.since = world.tick
	_rides[rider.id] = r
	world.combat.cancel_windup(rider)
	rider.queue.clear()
	world._clear_order(rider)
	rider.order = Entity.Order.HOLD
	rider.hidden = true
	rider.position = host.position
	rider.velocity = Vector2i.ZERO
	world._event("attach_started", {"id": rider.id, "host": host.id})
	return true


func riders_on(host_id: int) -> int:
	var n := 0
	for id: int in _rides:
		if (_rides[id] as Ride).host == host_id:
			n += 1
	return n


## Host id of a rider, -1 when it rides nothing (client and bot).
func host_of(rider_id: int) -> int:
	return (_rides[rider_id] as Ride).host if _rides.has(rider_id) else -1


## Cleanse on `host`: every rider drops off.
func cleanse(host: Entity) -> void:
	for id: int in _sorted_ids():
		if (_rides[id] as Ride).host == host.id:
			detach(id, "cleansed")


func detach(rider_id: int, reason: String) -> void:
	var r: Ride = _rides.get(rider_id)
	if r == null:
		return
	_rides.erase(rider_id)
	var rider: Entity = world.get_entity(rider_id)
	var host: Entity = world.get_entity(r.host)
	if rider != null and rider.alive:
		rider.hidden = false
		if host != null:
			rider.position = world._exit_point(host, rider.radius, false)
		if reason != "order":
			world._clear_order(rider)
	world._event("attach_ended", {"id": rider_id, "host": r.host, "reason": reason})


func tick() -> void:
	if _rides.is_empty():
		return
	for id: int in _sorted_ids():
		var r: Ride = _rides[id]
		var rider: Entity = world.get_entity(id)
		var host: Entity = world.get_entity(r.host)
		if rider == null or not rider.alive:
			detach(id, "rider_died")
		elif host == null or not host.alive:
			detach(id, "host_died")
		elif host.hidden or host.burrowed:
			detach(id, "host_gone")
		elif rider.order != Entity.Order.HOLD or not rider.queue.is_empty():
			detach(id, "order")
		else:
			rider.position = host.position
			if (world.tick - r.since) % PULSE == PULSE - 1:
				_pulse(id, r, rider, host)


func _pulse(id: int, r: Ride, rider: Entity, host: Entity) -> void:
	_host_buff(host, r, "speed", r.slow)
	_host_buff(host, r, "damage", r.weaken)
	if r.plague_every > 0 and (world.tick - r.since + 1) % r.plague_every == 0:
		world.abilities.plague.add(rider, host, {"dps": r.plague_dps}, r.ability_id)
	var amount := mini(r.drain, host.hp)
	if amount <= 0:
		return
	world.abilities.deal_damage(rider, host, amount, r.ability_id)
	world.abilities.heal(rider, rider, amount, r.ability_id)
	r.food_acc += amount * r.food_pct
	if r.food_acc >= 100 and rider.owner >= 0:
		world.add_resources(rider.owner, {"food": r.food_acc / 100})
		r.food_acc %= 100
	r.drained += amount
	if r.swell_every > 0 and r.stacks < SWELL_MAX and r.drained >= r.swell_every:
		r.drained -= r.swell_every
		r.stacks += 1
		_swell(rider, r)
	if not host.alive:
		detach(id, "host_died")


func _host_buff(host: Entity, r: Ride, stat: String, delta: int) -> void:
	if delta == 0:
		return
	var b := AbilityState.Buff.new()
	b.key = "attach#" + stat
	b.ability_id = r.ability_id
	b.type = "stat_mod"
	b.stat = stat
	b.mul_delta = delta
	b.ticks_left = HOST_BUFF_TICKS
	# Stronger effect = higher level, so the strongest rider's debuff wins.
	b.level = -delta
	world.abilities._add_buff(host, b, _rule)


func _swell(rider: Entity, r: Ride) -> void:
	for stat: String in ["damage", "armor"]:
		var b := AbilityState.Buff.new()
		b.key = "attach#swell_" + stat
		b.ability_id = r.ability_id
		b.type = "stat_mod"
		b.stat = stat
		b.mul_delta = 10 * r.stacks if stat == "damage" else 0
		b.add_milli = 1000 * r.stacks if stat == "armor" else 0
		b.ticks_left = SWELL_TICKS
		b.level = r.stacks
		world.abilities._add_buff(rider, b, _rule)
	world._event("attach_swelled", {"id": rider.id, "stacks": r.stacks})


func _sorted_ids() -> Array:
	var ids := _rides.keys()
	ids.sort()
	return ids


func hash_into(h) -> void:
	var ids := _sorted_ids()
	h.add_int(ids.size())
	for id: int in ids:
		var r: Ride = _rides[id]
		for v: int in [id, r.host, r.since, r.drained, r.stacks, r.food_acc]:
			h.add_int(v)
