## Ignition: fire sets flammable ground zones (oil, resin, web, paper, spores)
## on fire (docs/COMBOS.md, docs/CONCEPT.md "Example combo").
## - A zone unit opts in with data "zone": {"flammable": true, "burn_zone": id};
##   the burn rules live in data/zones/<id>.json.
## - Fire sources: units with "ignites" (their hits and splash), abilities with
##   "ignites" (cast area, and their burns on units), units of the fire element,
##   and any unit that is burning walking through a flammable zone.
## - A burning zone (duration s): its own aura (the slow) is off; a flare hits
##   enemies once in flare_radius; enemies inside take dps and take
##   damage_taken_pct of all damage; allies only with friendly_fire. After
##   spread_delay it lights flammable zones within spread_radius.
## - Zones with "extinguishes": ["fire"] (water, mud) put out burning zones they
##   overlap and cannot be lit while overlapped.
## Events: zone_ignited {id, unit, burn, pos, radius, ticks, source},
## zone_extinguished {id, by, pos}, zone_burnt_out {id, pos}.
## Deterministic: zone ids are processed in sorted order; no RNG.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const AbilityState = preload("ability_state.gd")

const KEY := "ignition"
## Data ability the burn buff and flare damage name (buff bar text).
const ABILITY := "zone_burning"
## A hit lights zones within this much of where it landed (plus splash).
const HIT_REACH := Fixed.SCALE * 3 / 4
const LINGER_TICKS := 5
const WALKER_INTERVAL := 5

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Zone unit ids known to this system (flammable or extinguishing), sorted.
var _zones: Array[int] = []
## Burning zone id -> {ticks, spread_at, rule (Dictionary), source}.
var _burning := {}
## Unit id -> damage taken percent this tick (inside a burning zone).
var _taken := {}
var _rule := GameData.EffectDef.new()


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


func is_burning(zone_id: int) -> bool:
	return _burning.has(zone_id)


## Percent of incoming damage for `t` (100 outside burning zones).
func taken_pct(t: Entity) -> int:
	return int(_taken.get(t.id, 100))


func _zone_def(e: Entity) -> Dictionary:
	return (world.data.units[e.type_id] as GameData.UnitDef).zone


## Called by abilities.tick with this tick's first event index.
func tick(from: int) -> void:
	var w = world
	_scan(w, from)
	if not _zones.is_empty() and w.tick % WALKER_INTERVAL == 0:
		_walkers(w)
	_burn(w)


func _scan(w, from: int) -> void:
	var evs: Array = w.events
	var n: int = evs.size()
	for i in range(from, n):
		var ev: Dictionary = evs[i]
		match str(ev["type"]):
			"attack_hit", "projectile_impact":
				var src: Entity = w.get_entity(ev["attacker"])
				if src != null and _ignites_unit(w, src):
					var ud: GameData.UnitDef = w.data.units[src.type_id]
					_ignite_near(ev["pos"], HIT_REACH + ud.splash_radius, src)
			"ability_cast":
				var a: GameData.AbilityDef = w.abilities.def(str(ev["ability"]))
				if a != null and a.ignites:
					var t: Entity = w.get_entity(ev["target"])
					var at: Vector2i = t.position if t != null else ev["pos"]
					_ignite_near(at, maxi(int(ev["radius"]), HIT_REACH), w.get_entity(ev["id"]))


func _ignites_unit(w, u: Entity) -> bool:
	if not u.is_unit():
		return false
	if (w.data.units[u.type_id] as GameData.UnitDef).ignites:
		return true
	return u.evolution != null and w.evolution.element_of(u) == "fire"


## From abilities.on_spawn for every unit with a "zone" block.
func register(e: Entity) -> void:
	if e == null or not e.is_unit():
		return
	var z := _zone_def(e)
	if z.is_empty() or _zones.has(e.id):
		return
	_zones.append(e.id)
	_zones.sort()
	if _puts_out(z):
		for id: int in _burning.keys():
			var b: Entity = world.get_entity(id)
			if b != null and _overlap(b, e):
				_extinguish(b, e.id)


func _puts_out(z: Dictionary) -> bool:
	return (z.get("extinguishes", []) as Array).has("fire")


func _radius_of(e: Entity) -> int:
	var z := _zone_def(e)
	var rule: Dictionary = world.data.burn_zones.get(str(z.get("burn_zone", "")), {})
	return Fixed.from_float(float(z.get("radius", rule.get("radius", 1.5))))


func _overlap(a: Entity, b: Entity) -> bool:
	return Fixed.dist(a.position, b.position) <= _radius_of(a) + _radius_of(b)


## Lights every flammable zone whose area is within `reach` of `at`.
func _ignite_near(at: Vector2i, reach: int, src: Entity) -> void:
	for id: int in _zones.duplicate():
		var z: Entity = world.get_entity(id)
		if z != null and z.alive and Fixed.dist(z.position, at) <= reach + _radius_of(z):
			ignite(z, src)


## Sets zone `z` on fire. False when it is not flammable, already burning or
## doused by an overlapping extinguisher.
func ignite(z: Entity, src: Entity) -> bool:
	var zd := _zone_def(z)
	if not bool(zd.get("flammable", false)) or _burning.has(z.id) or not z.alive:
		return false
	for id: int in _zones:
		var o: Entity = world.get_entity(id)
		if o != null and o.alive and o != z and _puts_out(_zone_def(o)) and _overlap(o, z):
			return false
	var rule: Dictionary = world.data.burn_zones.get(str(zd.get("burn_zone", "")), {})
	var ticks := Fixed.seconds_to_ticks(clampf(float(rule.get("duration", 4.0)), 3.0, 6.0))
	_burning[z.id] = {"ticks": ticks, "spread_at": world.tick + Fixed.seconds_to_ticks(float(rule.get("spread_delay", 0.5))),
		"rule": rule, "source": src.id if src != null else -1}
	# The zone lasts at least as long as its fire, then is consumed.
	var s: AbilityState = world.abilities._state(z)
	s.life_left = ticks + 1 if s.life_left <= 0 or s.life_left > ticks + 1 else s.life_left
	world._event("zone_ignited", {"id": z.id, "unit": z.type_id, "burn": str(zd.get("burn_zone", "")),
		"pos": z.position, "radius": _radius_of(z), "ticks": ticks, "source": src.id if src != null else -1})
	_flare(z, rule, src)
	return true


func _flare(z: Entity, rule: Dictionary, src: Entity) -> void:
	var dmg := int(rule.get("flare_damage", 0))
	if dmg <= 0:
		return
	var r := Fixed.from_float(float(rule.get("flare_radius", 2.5)))
	for t: Entity in _victims(z, r, rule):
		# One flare per bug per blaze: chain-lit zones do not stack bursts.
		if not _in_fire(t):
			_scorch(z, t, 0)
			world.abilities.deal_damage(src if src != null and src.alive else z, t, dmg, ABILITY)


## Units the fire of zone `z` reaches inside radius `r`, sorted by id.
func _victims(z: Entity, r: int, rule: Dictionary) -> Array[Entity]:
	var near: Array = []
	world.units_near(z.position, r, near, -999)
	var out: Array[Entity] = []
	var ff := bool(rule.get("friendly_fire", false))
	for t: Entity in near:
		if not t.alive or not t.is_unit() or t.hidden or t.air or t == z:
			continue
		if world.data.is_invulnerable_unit(t.type_id):
			continue
		if not ff and world.allied(t.owner, z.owner):
			continue
		if Fixed.dist(t.position, z.position) <= r + t.radius:
			out.append(t)
	out.sort_custom(func(a: Entity, b: Entity) -> bool: return a.id < b.id)
	return out


func _burn(w) -> void:
	_taken.clear()
	if _burning.is_empty():
		return
	var ids := _burning.keys()
	ids.sort()
	for id: int in ids:
		var z: Entity = w.get_entity(id)
		var row: Dictionary = _burning[id]
		if z == null or not z.alive:
			_burning.erase(id)
			continue
		row["ticks"] = int(row["ticks"]) - 1
		var rule: Dictionary = row["rule"]
		var r := _radius_of(z)
		var pct := int(rule.get("damage_taken_pct", 100))
		var dps := Fixed.from_float(float(rule.get("dps", 20))) / Fixed.TICK_RATE
		for t: Entity in _victims(z, r, rule):
			_taken[t.id] = maxi(int(_taken.get(t.id, 100)), pct)
			_scorch(z, t, dps)
		if int(row["spread_at"]) == w.tick:
			_spread(z, rule)
		if int(row["ticks"]) <= 0:
			# Spent: the fuel is gone, it cannot be lit again before it despawns.
			_burning.erase(id)
			_zones.erase(id)
			w._event("zone_burnt_out", {"id": id, "pos": z.position})


## The burn DoT: a lingering dot buff refreshed every tick inside the fire.
func _scorch(z: Entity, t: Entity, dot_milli: int) -> void:
	var s: AbilityState = world.abilities._state(t)
	for b in s.buffs:
		if b.key == KEY:
			b.ticks_left = LINGER_TICKS
			b.dot_milli = maxi(b.dot_milli, dot_milli)
			return
	var b := AbilityState.Buff.new()
	b.key = KEY
	b.ability_id = ABILITY
	b.type = "dot"
	b.dot_milli = dot_milli
	b.ticks_left = LINGER_TICKS
	b.source_id = z.id
	b.level = 1
	s.buffs.append(b)


func _spread(z: Entity, rule: Dictionary) -> void:
	var reach := Fixed.from_float(float(rule.get("spread_radius", 1.0)))
	_ignite_near(z.position, reach + _radius_of(z), z)


## Burning units (burn buff from the fire or an igniting ability) light
## the flammable zones they walk through.
func _walkers(w) -> void:
	for id: int in _zones.duplicate():
		var z: Entity = w.get_entity(id)
		if z == null or not z.alive:
			_zones.erase(id)
			continue
		if _burning.has(id) or not bool(_zone_def(z).get("flammable", false)):
			continue
		var near: Array = []
		w.units_near(z.position, _radius_of(z), near, -999)
		for t: Entity in near:
			if t.alive and t.is_unit() and not t.air and t != z and _on_fire(w, t):
				ignite(z, t)
				break


func _in_fire(t: Entity) -> bool:
	if t.ability_state != null:
		for b in t.ability_state.buffs:
			if b.key == KEY:
				return true
	return false


func _on_fire(w, t: Entity) -> bool:
	if t.ability_state == null:
		return false
	for b in t.ability_state.buffs:
		if b.type != "dot":
			continue
		if b.key == KEY:
			return true
		var a: GameData.AbilityDef = w.abilities.def(b.ability_id)
		if a != null and a.ignites:
			return true
	return false


func _extinguish(z: Entity, by: int) -> void:
	_burning.erase(z.id)
	world._event("zone_extinguished", {"id": z.id, "by": by, "pos": z.position})


func hash_into(h) -> void:
	h.add_int(_zones.size())
	for id: int in _zones:
		h.add_int(id)
	var ids := _burning.keys()
	ids.sort()
	h.add_int(ids.size())
	for id: int in ids:
		h.add_int(id)
		h.add_int(int(_burning[id]["ticks"]))
