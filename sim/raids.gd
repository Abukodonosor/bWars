## Neutral raids: constant pressure (docs/NEUTRALS.md, Raids and pressure).
##
## Each player has a raid clock. When it is due, the raid is planned
## `warning` seconds early: a target building (expansions first), a source
## nest (living raid nest nearest that target, matching the time of day) or a
## map-edge / on-target spawn, and a wave from the data wave table, weighted and
## picked on the world rng. The warning event carries the direction, text and
## planned units; at launch the wave spawns and attack-moves on the target,
## retargeting the player's nearest building as buildings fall. Wave level
## grows with game time, with the number of living raid nests, at night for
## nocturnal nests, and for targets near the map centre (which also bring the
## next raid sooner). A destroyed nest cancels its pending raid and never
## raids again. The pressure setting (off / low / normal / high / brutal)
## scales the first raid, intervals and wave sizes.
##
## Deterministic: integer ticks, players and raids in order, randomness only
## from the world rng, everything in hash_into().
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")

const PRESSURES: Array[String] = ["off", "low", "normal", "high", "brutal"]
const NEUTRAL := -1
## Raiders re-check their target this often (staggered by id).
const RETARGET_TICKS := 10
## Kamikaze raiders blow up when this close to an enemy body (edge to edge).
const KAMIKAZE_REACH := Fixed.SCALE * 3 / 5
## Edge spawns start this far behind the target, away from the map centre.
const EDGE_DISTANCE := 60 * Fixed.SCALE
## Hazard units that move drive this far past their target.
const DRIVE_THROUGH := 60 * Fixed.SCALE


class PlayerClock:
	var next_tick: int = 0
	## Planned raid waiting for its launch tick, or empty.
	var pending: Dictionary = {}
	var raids_sent: int = 0
	var bosses_sent: int = 0

	func hash_into(h) -> void:
		h.add_int(next_tick)
		h.add_int(raids_sent)
		h.add_int(bosses_sent)
		h.add_int(int(pending.get("raid", 0)))
		h.add_int(int(pending.get("spawn_tick", 0)))


class Raid:
	var id: int
	var player: int
	var wave: String
	var kind: String
	var level: int
	var source: int = -1
	var target: int = -1
	var raiders: Array[int] = []

	func hash_into(h) -> void:
		h.add_int(id)
		h.add_int(player)
		h.add_str(wave)
		h.add_int(level)
		h.add_int(target)
		h.add_int(raiders.size())
		for r in raiders:
			h.add_int(r)


## Owner module, held weakly (neutral owns this; a strong back-reference
## would be a RefCounted cycle that leaks every World).
var neutral:
	get:
		return _neutral_ref.get_ref()
var _neutral_ref: WeakRef
## The match's pressure level comes from world.rules (match options: off,
## low, normal, high, brutal); raids also need a map (map_setup), so bare test
## worlds stay quiet.
var pressure: String:
	get:
		return str(world.rules.pressure)
var _clocks: Array[PlayerClock] = []
var _raids: Array[Raid] = []
var _raider_of: Dictionary = {}
var _next_raid := 1
var _started := false


func _init(owner_neutral) -> void:
	_neutral_ref = weakref(owner_neutral)


var world:
	get:
		return neutral.world


func rules() -> Dictionary:
	return world.data.raid_rules


## Match setting. Unknown names are ignored. Changing it mid-match keeps the
## current clocks; it applies from the next raid.
func set_pressure(p: String) -> void:
	if PRESSURES.has(p):
		world.rules.pressure = p


func enabled() -> bool:
	var r := rules()
	return not r.is_empty() and neutral.has_map and world.rules.raids_enabled() \
		and bool((r.get("pressure", {}) as Dictionary).get(pressure, {}).get("enabled", false))


func _pct(key: String) -> int:
	return int((rules()["pressure"] as Dictionary)[pressure].get(key, 100))


static func _ticks(seconds: Variant) -> int:
	return int(roundf(float(seconds) * Fixed.TICK_RATE))


# --- Queries (client, bots, tests) ---

func is_raider(e: Entity) -> bool:
	return e != null and _raider_of.has(e.id)


## Active raids: [{id, player, wave, kind, level, source, target, raiders}].
func raids() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in _raids:
		out.append({"id": r.id, "player": r.player, "wave": r.wave, "kind": r.kind, "level": r.level,
			"source": r.source, "target": r.target, "raiders": r.raiders.duplicate()})
	return out


## Ticks until the player's next raid leaves (-1 when raids are off).
func next_raid_in(player: int) -> int:
	if not enabled() or player >= _clocks.size():
		return -1
	return maxi(0, _clocks[player].next_tick - world.tick)


## The planned raid announced to `player`, or {} (same fields as raid_warning).
func pending(player: int) -> Dictionary:
	return _clocks[player].pending.duplicate() if player < _clocks.size() else {}


# --- Per tick ---

func tick() -> void:
	if not enabled():
		return
	if not _started:
		_start()
	var warn := _ticks(rules()["warning"])
	for p in _clocks.size():
		var c := _clocks[p]
		if world.defeated.has(p):
			continue
		if c.pending.is_empty() and world.tick >= c.next_tick - warn:
			_plan(p, c)
		if not c.pending.is_empty() and world.tick >= int(c.pending["spawn_tick"]):
			_launch(p, c)
	_update_raiders()


func _start() -> void:
	_started = true
	var first := _ticks(rules()["first_raid"]) * _pct("first_pct") / 100
	for p in world.players.size():
		var c := PlayerClock.new()
		c.next_tick = world.tick + first
		_clocks.append(c)


func _interval() -> int:
	var lo := _ticks(rules()["interval_min"])
	var hi := maxi(lo, _ticks(rules()["interval_max"]))
	return world.rng.range_int(lo, hi) * _pct("interval_pct") / 100


# --- Planning ---

func _plan(p: int, c: PlayerClock) -> void:
	var target := target_for(p)
	if target == null:
		c.next_tick = world.tick + _interval()
		return
	var r := rules()
	var minute: int = world.tick / (60 * Fixed.TICK_RATE)
	var night: bool = neutral.is_night()
	var nests := _living_nests()
	var level: int = 1 + int(minute / maxf(1.0, float(r.get("level_minutes", 4))))
	level += mini(int(r.get("nest_level_cap", 2)), nests.size() / maxi(1, int(r.get("level_nests", 6))))
	var central := _central(target)
	if central:
		level += int(r.get("center_threat_level", 1))
	var boss_due: bool = minute >= int(float(r.get("boss_every_minutes", 10)) * (c.bosses_sent + 1))
	var picks: Array[Dictionary] = []
	var total := 0
	for want_boss in ([true, false] if boss_due else [false]):
		for w: Dictionary in r["waves"]:
			if (str(w["kind"]) == "boss") != want_boss:
				continue
			var time := str(w.get("time", "any"))
			if (time == "day" and night) or (time == "night" and not night):
				continue
			if minute < int(w.get("min_minute", 0)) or (w.has("max_minute") and minute > int(w["max_minute"])):
				continue
			var src: Entity = null
			var sources: Array = w.get("sources", [])
			if not sources.is_empty():
				src = _nearest_nest(nests, sources, target)
				if src == null:
					continue
			var lvl := level
			if src != null and night and world.data.buildings[src.type_id].has_tag("nocturnal"):
				lvl += int(r.get("night_level", 1))
			lvl = mini(lvl, int(r.get("max_level", 10)))
			if lvl < int(w.get("min_level", 1)):
				continue
			var weight := int(w.get("weight", 1))
			total += weight
			picks.append({"wave": w, "source": src, "level": lvl, "weight": weight})
		if not picks.is_empty():
			break
	if picks.is_empty():
		c.next_tick = world.tick + _interval()
		return
	var roll: int = world.rng.range_int(1, total)
	var pick: Dictionary = picks[0]
	for k in picks:
		roll -= int(k["weight"])
		if roll <= 0:
			pick = k
			break
	var w: Dictionary = pick["wave"]
	var src: Entity = pick["source"]
	var spawn_mode := str(w.get("spawn", "nest"))
	var from: Vector2i
	if spawn_mode == "target":
		from = target.position
	elif spawn_mode == "edge" or src == null:
		from = _edge_behind(target.position)
	else:
		from = src.position
	var units := _composition(w, int(pick["level"]))
	var dir := compass(target.position, from) if spawn_mode != "target" else "above"
	var text := "%s incoming from the %s" % [w["name"], dir] if spawn_mode != "target" else "%s: %s" % [w["name"], "get clear!"]
	var raid_id := _next_raid
	_next_raid += 1
	c.pending = {"raid": raid_id, "player": p, "wave": w["id"], "name": w["name"], "kind": w["kind"], "level": pick["level"],
		"source": src.id if src != null else -1, "from": from, "target": target.id, "target_pos": target.position,
		"direction": dir, "text": text, "spawn": spawn_mode, "units": units,
		"spawn_tick": maxi(c.next_tick, world.tick + 1), "eta_ticks": maxi(c.next_tick, world.tick + 1) - world.tick,
		"central": central, "boss": str(w["kind"]) == "boss"}
	var ev := c.pending.duplicate()
	ev.erase("spawn_tick")
	world._event("raid_warning", ev)


## Units per wave entry at `level`, scaled by the pressure size percent.
func _composition(w: Dictionary, level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var any := 0
	for u: Dictionary in w["units"]:
		var per_milli := int(roundf(float(u.get("per_level", 0.0)) * 1000.0))
		var n: int = (int(u["count"]) * 1000 + per_milli * (level - 1)) / 1000
		n = n * _pct("size_pct") / 100
		any += n
		out.append({"unit": u["unit"], "count": n})
	if any == 0 and not out.is_empty():
		out[0]["count"] = 1
	return out


func _launch(p: int, c: PlayerClock) -> void:
	var plan := c.pending
	c.pending = {}
	var target: Entity = world.get_entity(int(plan["target"]))
	var src: Entity = world.get_entity(int(plan["source"])) if int(plan["source"]) >= 0 else null
	var interval := _interval()
	if bool(plan["central"]):
		interval = interval * int(rules().get("center_threat_interval_pct", 100)) / 100
	c.next_tick = world.tick + interval
	if int(plan["source"]) >= 0 and src == null:
		world._event("raid_cancelled", {"raid": plan["raid"], "player": p, "reason": "nest destroyed"})
		return
	if target == null:
		target = target_for(p)
		if target == null:
			world._event("raid_cancelled", {"raid": plan["raid"], "player": p, "reason": "no target"})
			return
	var raid := Raid.new()
	raid.id = int(plan["raid"])
	raid.player = p
	raid.wave = plan["wave"]
	raid.kind = plan["kind"]
	raid.level = int(plan["level"])
	raid.source = int(plan["source"])
	raid.target = target.id
	var from: Vector2i = target.position if str(plan["spawn"]) == "target" else plan["from"]
	if src != null and str(plan["spawn"]) == "nest":
		from = src.position
	var k := 0
	for entry: Dictionary in plan["units"]:
		for i in int(entry["count"]):
			var off: Vector2i = Vector2i.ZERO
			if str(plan["spawn"]) != "target":
				var r: int = (src.radius if src != null else 0) + Fixed.SCALE + (k / 8) * Fixed.SCALE
				off = neutral._ring(k, r)
			var e: Entity = neutral.spawn_neutral(entry["unit"], from + off)
			raid.raiders.append(e.id)
			_raider_of[e.id] = raid.id
			_order(e, target)
			k += 1
	_raids.append(raid)
	c.raids_sent += 1
	if raid.kind == "boss":
		c.bosses_sent += 1
	world._event("raid_launched", {"raid": raid.id, "player": p, "wave": raid.wave, "kind": raid.kind, "level": raid.level,
		"source": raid.source, "target": raid.target, "units": raid.raiders.duplicate()})


# --- Targets ---

## Where a raid on `player` goes: an expansion first (the one nearest a living
## raid nest), else the main base, else the player's building nearest the map
## centre. null when the player has no buildings.
func target_for(player: int) -> Entity:
	var bases: Array[Entity] = []
	var any: Array[Entity] = []
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player:
			any.append(e)
			if (world.data.buildings[e.type_id] as GameData.BuildingDef).is_dropoff():
				bases.append(e)
	if any.is_empty():
		return null
	var pool: Array[Entity] = bases.slice(1) if bases.size() > 1 else (bases if not bases.is_empty() else any)
	var nests := _living_nests()
	var best: Entity = null
	var best_d := 0
	for b in pool:
		var d: int = _nearest_dist(nests, b.position) if not nests.is_empty() else Fixed.dist(b.position, neutral.map_center)
		if best == null or d < best_d:
			best = b
			best_d = d
	return best


func _nearest_dist(list: Array[Entity], p: Vector2i) -> int:
	var best := -1
	for e in list:
		var d := Fixed.dist(e.position, p)
		if best < 0 or d < best:
			best = d
	return best


func _living_nests() -> Array[Entity]:
	var out: Array[Entity] = []
	for s: Dictionary in neutral.structures():
		var e: Entity = world.get_entity(int(s["id"]))
		if e != null and (world.data.buildings[e.type_id] as GameData.BuildingDef).has_tag("raid_nest"):
			out.append(e)
	return out


func _nearest_nest(nests: Array[Entity], types: Array, target: Entity) -> Entity:
	var best: Entity = null
	var best_d := 0
	for n in nests:
		if not types.has(n.type_id):
			continue
		var d := Fixed.dist(n.position, target.position)
		if best == null or d < best_d:
			best = n
			best_d = d
	return best


func _central(target: Entity) -> bool:
	var radius := Fixed.from_float(float(rules().get("center_threat_radius", 0.0)))
	return neutral.has_map and radius > 0 and Fixed.dist(target.position, neutral.map_center) <= radius


func _edge_behind(p: Vector2i) -> Vector2i:
	var c: Vector2i = neutral.map_center
	var dir := p - c
	if dir == Vector2i.ZERO:
		dir = Vector2i(0, -1000)
	var out := Fixed.step_toward(p, p + dir, EDGE_DISTANCE)
	if neutral.has_map:
		out = Vector2i(clampi(out.x, Fixed.SCALE, neutral.map_size.x - Fixed.SCALE),
			clampi(out.y, Fixed.SCALE, neutral.map_size.y - Fixed.SCALE))
	return out


## Eight-way compass word for where `from` lies seen from `at` (y grows south).
static func compass(at: Vector2i, from: Vector2i) -> String:
	var dx := from.x - at.x
	var dy := from.y - at.y
	var ns := "north" if dy < 0 else "south"
	var ew := "west" if dx < 0 else "east"
	if absi(dx) * 5 < absi(dy) * 2:
		return ns
	if absi(dy) * 5 < absi(dx) * 2:
		return ew
	return ns + ew


# --- Raiders ---

func _order(e: Entity, target: Entity) -> void:
	var q := Entity.QueuedOrder.new()
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	if ud.has_tag("hazard"):
		# Hazards that move drive straight through (lawn mower); fixed ones stay.
		if e.speed <= 0:
			return
		q.order = Entity.Order.MOVE
		var d := maxi(1, Fixed.dist(e.position, target.position))
		q.target_pos = e.position + (target.position - e.position) * (d + DRIVE_THROUGH) / d
		if neutral.has_map:
			q.target_pos = Vector2i(clampi(q.target_pos.x, 0, neutral.map_size.x), clampi(q.target_pos.y, 0, neutral.map_size.y))
	else:
		q.order = Entity.Order.ATTACK_MOVE
		q.target_pos = target.position
	world._start_order(e, q)


func _update_raiders() -> void:
	var kept: Array[Raid] = []
	for raid in _raids:
		var alive: Array[int] = []
		for id in raid.raiders:
			if world.get_entity(id) != null:
				alive.append(id)
			else:
				_raider_of.erase(id)
		raid.raiders = alive
		if alive.is_empty():
			world._event("raid_defeated", {"raid": raid.id, "player": raid.player, "wave": raid.wave})
			continue
		kept.append(raid)
		for id in alive:
			var u: Entity = world.get_entity(id)
			var ud: GameData.UnitDef = world.data.units[u.type_id]
			if ud.has_tag("kamikaze") and _enemy_touching(u):
				world._event("kamikaze", {"id": u.id, "raid": raid.id, "pos": u.position})
				# Its death ability goes off in neutral._late_deaths this same tick.
				world._kill(u, -1)
				continue
			if ud.has_tag("hazard") or (world.tick + id) % RETARGET_TICKS != 0:
				continue
			var t: Entity = world.get_entity(raid.target)
			if t == null or u.order == Entity.Order.IDLE:
				t = _nearest_building(u, raid.player)
				if t == null:
					continue
				raid.target = t.id
			# Each raider re-aims on its own check: idle, or still marching on a fallen target.
			if u.order == Entity.Order.IDLE or (u.order == Entity.Order.ATTACK_MOVE and u.target_pos != t.position):
				_order(u, t)
	_raids = kept


func _enemy_touching(u: Entity) -> bool:
	for e: Entity in world.entities():
		if e.alive and e.owner >= 0 and e.kind != Entity.Kind.RESOURCE and not e.hidden \
				and Fixed.dist(u.position, e.position) - u.radius - e.radius <= KAMIKAZE_REACH:
			return true
	return false


## The raided player's building nearest `u`, else any player's.
func _nearest_building(u: Entity, player: int) -> Entity:
	var best: Entity = null
	var best_d := 0
	var best_any: Entity = null
	var best_any_d := 0
	for e: Entity in world.entities():
		if not e.alive or e.kind != Entity.Kind.BUILDING or e.owner < 0:
			continue
		var d := Fixed.dist(u.position, e.position)
		if e.owner == player and (best == null or d < best_d):
			best = e
			best_d = d
		if best_any == null or d < best_any_d:
			best_any = e
			best_any_d = d
	return best if best != null else best_any


func hash_into(h) -> void:
	h.add_int(_next_raid)
	h.add_int(_clocks.size())
	for c in _clocks:
		c.hash_into(h)
	h.add_int(_raids.size())
	for r in _raids:
		r.hash_into(h)
