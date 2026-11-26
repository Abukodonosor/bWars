## Per-tick invariant checks for fuzzing and full simulated matches. Call
## check_tick() after every World.step(). Hard violations (state that must
## never happen) go to `violations`; soft findings worth a look but legal in
## odd states (a unit stuck while ordered, a long overlap) go to `findings`.
## Every entry carries the tick so a seed + tick reproduces it.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")

## A unit ordered to move that has not moved for this long is reported.
const STUCK_TICKS := 20 * Fixed.TICK_RATE
## Two solids of one layer may overlap briefly (soft collisions); deeper than
## half the smaller radius for this long is reported.
const OVERLAP_TICKS := 3 * Fixed.TICK_RATE
const OVERLAP_EVERY := 5
## No sim mechanic moves a unit this far in one tick (a dash sets position,
## not velocity), so anything above it is a broken integration.
const MAX_STEP := 4 * Fixed.SCALE
## Hard cap so a broken run does not print thousands of lines.
const MAX_REPORTS := 200

var world
var violations: Array[String] = []
var findings: Array[String] = []

var _prev_used: Dictionary = {}
## id -> [position, tick it last moved, order]
var _still: Dictionary = {}
## "a:b" -> first tick seen deep
var _overlap_since: Dictionary = {}
var _reported: Dictionary = {}
## id -> tick its attack target was first seen gone
var _dangling: Dictionary = {}


func _init(w) -> void:
	world = w


func _violation(msg: String) -> void:
	if violations.size() < MAX_REPORTS:
		violations.append("t%d %s" % [world.tick, msg])


func _finding(key: String, msg: String) -> void:
	# One report per key: a stuck unit is one finding, not one per tick.
	if _reported.has(key) or findings.size() >= MAX_REPORTS:
		return
	_reported[key] = true
	findings.append("t%d %s" % [world.tick, msg])


func check_tick() -> void:
	_check_players()
	var units: Array = []
	for e: Entity in world.entities():
		if not e.alive:
			_violation("dead entity %d (%s) still listed after the tick" % [e.id, e.type_id])
			continue
		_check_hp(e)
		if e.is_unit():
			_check_unit(e)
			if not e.hidden and not e.in_tunnel:
				units.append(e)
	if world.tick % OVERLAP_EVERY == 0:
		_check_overlaps(units)


func _check_players() -> void:
	for p in world.players.size():
		for k: String in world.players[p]:
			if int(world.players[p][k]) < 0:
				_violation("player %d has negative %s (%d)" % [p, k, world.players[p][k]])
		var used: int = world.supply_used(p)
		var cap: int = world.supply_cap(p)
		# Losing a supply building may leave a player above cap; growing past
		# it (training or mutating into a bigger unit) must not happen.
		if used > cap and used > int(_prev_used.get(p, 0)):
			_violation("player %d supply grew above cap (%d/%d)" % [p, used, cap])
		_prev_used[p] = used


func _check_hp(e: Entity) -> void:
	if e.kind == Entity.Kind.RESOURCE:
		if e.resource_amount < 0:
			_violation("resource %d has negative amount %d" % [e.id, e.resource_amount])
		return
	var top: int = world.abilities.max_hp(e)
	if e.hp <= 0:
		_violation("%s %d alive with hp %d" % [e.type_id, e.id, e.hp])
	elif e.hp > top:
		_violation("%s %d hp %d above max %d" % [e.type_id, e.id, e.hp, top])


func _check_unit(u: Entity) -> void:
	var v: Vector2i = u.velocity
	if absi(v.x) > MAX_STEP or absi(v.y) > MAX_STEP:
		_violation("%s %d huge velocity %s" % [u.type_id, u.id, v])
	if not u.hidden and not world.map_bounds.has_point(u.position):
		_violation("%s %d off the map at %s" % [u.type_id, u.id, u.position])
	# Dangling target: an attack order on something gone must be cleared
	# within a tick (the sim handles death by clearing or retargeting).
	if u.order == Entity.Order.ATTACK and world.get_entity(u.attack_target) == null:
		var since: int = _dangling.get(u.id, world.tick)
		_dangling[u.id] = since
		if world.tick - since > 1:
			_violation("%s %d attacks missing entity %d" % [u.type_id, u.id, u.attack_target])
	else:
		_dangling.erase(u.id)
	_check_stuck(u)


func _check_stuck(u: Entity) -> void:
	var walking := u.order == Entity.Order.MOVE or u.order == Entity.Order.ATTACK_MOVE \
		or u.order == Entity.Order.PATROL \
		or (u.order == Entity.Order.GATHER and u.gather_phase != Entity.GatherPhase.HARVEST) \
		or (u.order == Entity.Order.BUILD and not u.build_joined)
	var rec: Array = _still.get(u.id, [])
	if not walking:
		_still.erase(u.id)
		return
	if rec.is_empty() or rec[0] != u.position or rec[2] != u.order:
		_still[u.id] = [u.position, world.tick, u.order]
		return
	if world.tick - int(rec[1]) >= STUCK_TICKS:
		_finding("stuck:%d:%d" % [u.id, rec[1]], "%s %d (player %d) stuck %d s with order %s at %s (target %s / %d)" % [
			u.type_id, u.id, u.owner, (world.tick - int(rec[1])) / Fixed.TICK_RATE,
			Entity.Order.keys()[u.order], u.position, u.target_pos, u.target_id])


func _passes_through(u: Entity) -> bool:
	# Gathering workers walk through each other (SC2 mineral line), and
	# units on their way into a building or a site may brush its edge.
	return u.order == Entity.Order.GATHER or u.order == Entity.Order.MUTATE or u.order == Entity.Order.BUILD \
		or u.order == Entity.Order.ENTER_TUNNEL


func _check_overlaps(units: Array) -> void:
	var seen := {}
	for i in units.size():
		var a: Entity = units[i]
		if a.air or a.burrowed or _passes_through(a):
			continue
		for j in range(i + 1, units.size()):
			var b: Entity = units[j]
			if b.air or b.burrowed or _passes_through(b):
				continue
			var need := mini(a.radius, b.radius) / 2
			var d := Fixed.dist(a.position, b.position)
			if d < a.radius + b.radius - need:
				var key := "%d:%d" % [a.id, b.id]
				seen[key] = true
				var since: int = _overlap_since.get(key, world.tick)
				_overlap_since[key] = since
				if world.tick - since >= OVERLAP_TICKS:
					_finding("overlap:" + key, "%s %d and %s %d overlap more than half a radius for %d s (dist %d, radii %d+%d)" % [
						a.type_id, a.id, b.type_id, b.id, (world.tick - since) / Fixed.TICK_RATE, d, a.radius, b.radius])
	for key: String in _overlap_since.keys():
		if not seen.has(key):
			_overlap_since.erase(key)
