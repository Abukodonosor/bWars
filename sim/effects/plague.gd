## Plague: a stacking disease (docs/PARASITES.md). Ability effect "plague"
## {"dps", "duration", "max_stacks", "jump", "jump_every"}; riders give it too
## (sim/attach.gd, "plague_every").
## - Each stack deals `dps` a second; a new dose adds a stack up to
##   `max_stacks` (default 5) and refreshes the timer.
## - When the timer runs out one stack fades and the timer restarts.
## - Every `jump_every` seconds one stack jumps to the nearest ally of the
##   host within `jump` that is not capped (lowest id on ties): plague
##   spreads through clumps, never to the plaguer's own side.
## - Effect "cleanse" cures it (healers).
## Events: plague_applied {id, source, stacks}, plague_spread {from, to,
## stacks}, plague_cured {id}. Integer math, id-sorted walks: deterministic.
extends RefCounted

const Fixed = preload("../fixed.gd")
const Entity = preload("../entity.gd")

const PULSE := Fixed.TICK_RATE

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Unit id -> Row.
var _rows := {}


class Row:
	var stacks := 1
	var max_stacks := 5
	var dps := 1
	var duration := 8 * Fixed.TICK_RATE
	var left := 0
	var jump := 0
	var jump_every := 0
	var source := -1
	var owner := -1
	var ability_id := ""
	var since := 0


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


func stacks_of(unit_id: int) -> int:
	return (_rows[unit_id] as Row).stacks if _rows.has(unit_id) else 0


## One dose from `src` on `t`. False when `t` cannot catch it.
func add(src: Entity, t: Entity, p: Dictionary, ability_id: String) -> bool:
	if src == null:
		return false
	var k := Row.new()
	k.max_stacks = maxi(1, roundi(float(p.get("max_stacks", 5.0))))
	k.dps = maxi(1, roundi(float(p.get("dps", 1.0))))
	k.duration = maxi(PULSE, roundi(float(p.get("duration", 8.0)) * Fixed.TICK_RATE))
	k.jump = Fixed.from_float(float(p.get("jump", 3.0)))
	k.jump_every = roundi(float(p.get("jump_every", 2.0)) * Fixed.TICK_RATE)
	k.source = src.id
	k.owner = src.owner
	k.ability_id = ability_id
	return _add(t, k)


## Adds a stack shaped like `k` (a fresh row copies it).
func _add(t: Entity, k: Row) -> bool:
	if not _can_catch(t, k.owner):
		return false
	var r: Row = _rows.get(t.id)
	if r == null:
		r = Row.new()
		for f: String in ["max_stacks", "dps", "duration", "jump", "jump_every", "source", "owner", "ability_id"]:
			r.set(f, k.get(f))
		r.since = world.tick
		r.stacks = 0
		_rows[t.id] = r
	r.stacks = mini(r.max_stacks, r.stacks + 1)
	r.left = r.duration
	world._event("plague_applied", {"id": t.id, "source": k.source, "stacks": r.stacks})
	return true


func cleanse(t: Entity) -> void:
	if t != null and _rows.erase(t.id):
		world._event("plague_cured", {"id": t.id})


func _can_catch(t: Entity, plaguer: int) -> bool:
	return t != null and t.alive and t.is_unit() and not t.hidden and not t.burrowed \
		and not world.allied(t.owner, plaguer) and not world.data.is_invulnerable_unit(t.type_id)


func tick() -> void:
	if _rows.is_empty():
		return
	var ids := _rows.keys()
	ids.sort()
	for id: int in ids:
		var t: Entity = world.get_entity(id)
		var r: Row = _rows[id]
		if t == null or not t.alive:
			_rows.erase(id)
			continue
		var age: int = world.tick - r.since
		if age % PULSE == PULSE - 1:
			world.abilities.deal_damage(world.get_entity(r.source), t, r.dps * r.stacks, r.ability_id)
			if not t.alive:
				_rows.erase(id)
				continue
		if r.jump_every > 0 and age % r.jump_every == r.jump_every - 1:
			_jump(t, r)
		r.left -= 1
		if r.left <= 0:
			r.stacks -= 1
			r.left = r.duration
			if r.stacks <= 0:
				_rows.erase(id)


func _jump(t: Entity, r: Row) -> void:
	var best: Entity = null
	var best_d := 0
	for e: Entity in world.entities():
		if e.id == t.id or not world.allied(e.owner, t.owner) or not _can_catch(e, r.owner):
			continue
		if stacks_of(e.id) >= r.max_stacks:
			continue
		var d := Fixed.dist(e.position, t.position)
		if d > r.jump + e.radius + t.radius:
			continue
		if best == null or d < best_d or (d == best_d and e.id < best.id):
			best = e
			best_d = d
	if best == null:
		return
	if _add(best, r):
		world._event("plague_spread", {"from": t.id, "to": best.id, "stacks": stacks_of(best.id)})


func hash_into(h) -> void:
	var ids := _rows.keys()
	ids.sort()
	h.add_int(ids.size())
	for id: int in ids:
		var r: Row = _rows[id]
		for v: int in [id, r.stacks, r.left, r.source, r.since]:
			h.add_int(v)
