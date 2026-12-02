## Production, query half (production.gd extends this): constants, state,
## role supply and need, unit options, free buildings and producer counts.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const AiData = preload("ai_data.gd")

## Units walking to or inside one building at once.
const MAX_PER_BUILDING := 3
## Fighters this far from home are not pulled back to evolve.
const EVOLVE_RANGE := 26 * Fixed.SCALE
## Share of fighters evolved when the plan names no evolutions.
const DEFAULT_EVOLVE_PCT := 30

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
## role -> Array of worker mutations producing that role (sorted by id).
var _by_role: Dictionary = {}
## Fighter evolutions: [MutationDef] whose from_unit is not a worker.
var _evolutions: Array = []


func _init(b) -> void:
	_bot_ref = weakref(b)
	var w = b.world
	var ids: Array = w.data.mutations.keys()
	ids.sort()
	var worker: String = b.economy.worker_type
	for id: String in ids:
		var m: GameData.MutationDef = w.data.mutations[id]
		if not w.data.available_to_species(m.id, b.species) or not w.data.available_to_species(m.building, b.species):
			continue
		var to: GameData.UnitDef = w.data.units.get(m.to_unit)
		var bd: GameData.BuildingDef = w.data.buildings.get(m.building)
		if to == null or bd == null or bd.faction != b.faction:
			continue
		if m.from_unit == worker:
			var r := AiData.role_of(to)
			if not _by_role.has(r):
				_by_role[r] = []
			(_by_role[r] as Array).append(m)
		elif AiData.role_of(w.data.units.get(m.from_unit)) not in ["worker", "hero", "summon", ""]:
			_evolutions.append(m)


## Supply per role in the current army (mutating units count as what they become).
func role_supply() -> Dictionary:
	var out := {}
	var w = bot.world
	for t: String in bot.snap.unit_count:
		var ud: GameData.UnitDef = w.data.units[t]
		var r := AiData.role_of(ud)
		if r in ["worker", "hero", "summon"]:
			continue
		out[r] = int(out.get(r, 0)) + ud.supply * int(bot.snap.unit_count[t])
	for j: Dictionary in bot.jobs_of_kind("mutate"):
		var u: Entity = w.get_entity(j["units"][0])
		var to_id: String = str(u.get("mutation_to")) if u != null and u.get("mutation_to") != null else ""
		if to_id.is_empty() and u != null and w.data.mutations.has(u.mutation_id):
			to_id = (w.data.mutations[u.mutation_id] as GameData.MutationDef).to_unit
		if u != null and w.data.units.has(to_id):
			var to: GameData.UnitDef = w.data.units[to_id]
			var r := AiData.role_of(to)
			out[r] = int(out.get(r, 0)) + to.supply
	return out


## Roles ordered by how far below their planned share they are (biggest gap first).
func roles_by_need() -> Array[String]:
	var army: Dictionary = bot.plan["army"]
	var have := role_supply()
	var total := 1
	for r: String in have:
		total += int(have[r])
	var weight_sum := 0
	for r: String in army:
		weight_sum += int(army[r])
	var scored: Array = []
	for r: String in army:
		if int(army[r]) <= 0:
			continue
		var want_pct := int(army[r]) * 1000 / maxi(1, weight_sum)
		var have_pct := int(have.get(r, 0)) * 1000 / total
		scored.append([want_pct - have_pct, r])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array[String] = []
	for s: Array in scored:
		out.append(s[1])
	return out


## Worker mutations for a role, preferred units first.
func options_for(role: String) -> Array:
	var opts: Array = (_by_role.get(role, []) as Array).duplicate()
	var prefer: Array = (bot.plan["prefer"] as Dictionary).get(role, [])
	opts.sort_custom(func(a: GameData.MutationDef, b: GameData.MutationDef) -> bool:
		var ia := prefer.find(a.to_unit)
		var ib := prefer.find(b.to_unit)
		ia = ia if ia >= 0 else 99
		ib = ib if ib >= 0 else 99
		return ia < ib or (ia == ib and a.id < b.id))
	return opts


## A finished own building of `type_id` with room for one more mutation.
func _free_building(type_id: String) -> Entity:
	var w = bot.world
	var best: Entity = null
	var best_n := MAX_PER_BUILDING
	for b: Entity in bot.snap.buildings:
		if b.type_id != type_id or b.constructing:
			continue
		var n := 0
		for u: Entity in bot.snap.mutating:
			if u.target_id == b.id:
				n += 1
		for j: Dictionary in bot.jobs_of_kind("mutate"):
			var u: Entity = w.get_entity(j["units"][0])
			if u != null and u.target_id == b.id:
				n += 1
		var slots: int = int((w.data.buildings[b.type_id] as GameData.BuildingDef).get("mutation_slots")) \
			if (w.data.buildings[b.type_id] as GameData.BuildingDef).get("mutation_slots") != null else 0
		if slots > 0 and n >= slots:
			continue
		if n < best_n:
			best_n = n
			best = b
	return best


func gatherer_floor() -> int:
	var p: Dictionary = bot.personality
	var halls := maxi(1, bot.economy._finished_halls().size())
	var floor_n := int(p["min_gatherers"]) * int(bot.difficulty["economy_percent"]) / 100
	return mini(floor_n + (halls - 1) * 4, int(p["max_workers"]))


## Which mutation building to duplicate when money floats: the one making
## the most-needed role.
func most_wanted_building() -> String:
	for role: String in roles_by_need():
		var opts := options_for(role)
		for m: GameData.MutationDef in opts:
			if int(bot.snap.finished_count.get(m.building, 0)) > 0:
				return m.building
	return ""


## Buildings that turn out units (town halls and mutation buildings).
func producer_count() -> int:
	var n := 0
	for b: Entity in bot.snap.buildings:
		if not b.constructing and not bot.world.data.mutations_for_building(b.type_id).is_empty():
			n += 1
	return n


# --- Evolutions (fighter -> stronger fighter) ---

## Every building that makes a unit for the plan's roles, sorted.
func all_buildings() -> Array[String]:
	var out: Array[String] = []
	for role: String in _by_role:
		for m: GameData.MutationDef in _by_role[role]:
			if not out.has(m.building):
				out.append(m.building)
	out.sort()
	return out
