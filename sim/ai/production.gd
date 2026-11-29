## Production and mutation manager: turns workers into the army the plan asks
## for (army share by role, data/ai/plans), evolves fighters further where the
## data offers it (soldier -> major, and any fighter mutation the evolution
## system adds), trains the hero and revives it when it falls.
##
## Unit choice is by role, from tags (AiData.role_of), so new roster units
## join the plan without code: the plan's "prefer" list goes first, then any
## unit of that role the bot's species can make.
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


func think() -> void:
	_revive_hero()
	_train_hero()
	_mutate_workers()
	_evolve_fighters()


# --- Army composition ---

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


func _mutate_workers() -> void:
	var tries := 0
	while bot.budget() > 0 and tries < 3:
		tries += 1
		if bot.snap.workers.size() <= gatherer_floor():
			return
		var done := false
		for role: String in roles_by_need():
			var opts := options_for(role)
			if opts.is_empty():
				continue
			var picked := false
			for m: GameData.MutationDef in opts:
				var b := _free_building(m.building)
				if b == null:
					continue
				var gates: Array[String] = bot.mutation_missing(m)
				if not gates.is_empty():
					# Tier gate (roster requires): build it, try another unit now.
					for g: String in gates:
						bot.economy.request_tech(g)
					continue
				var workers: Array[Entity] = bot.economy.pick_workers(1, b.position)
				if workers.is_empty():
					return
				if not bot.mutation_error(workers[0], b, m).is_empty():
					continue
				picked = true
				if not bot.can_afford(bot.mutation_cost(workers[0], m)):
					return  # save up for the unit the army needs most
				if not bot.mutate(workers[0], b, m):
					return
				bot.snap.workers.erase(workers[0])
				done = true
				break
			if not picked:
				# The role's building is missing: ask the economy for it.
				bot.economy.request_tech((opts[0] as GameData.MutationDef).building)
				continue
			break
		if not done:
			return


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

func _evolve_fighters() -> void:
	if bot.budget() <= 0 or _evolutions.is_empty() or bot.army.in_combat():
		return
	var evolve: Dictionary = bot.plan["evolve"]
	var home: Vector2i = bot.snap.main_base(bot.world, bot.start)
	for m: GameData.MutationDef in _evolutions:
		var pct := int(evolve.get(m.id, -1))
		if pct < 0:
			pct = 0 if bot.plan.get("has_evolve", false) else DEFAULT_EVOLVE_PCT
		if pct <= 0:
			continue
		var from_n := int(bot.snap.unit_count.get(m.from_unit, 0))
		var to_n := int(bot.snap.unit_count.get(m.to_unit, 0))
		if to_n * 100 >= (from_n + to_n) * pct:
			continue
		var b := _free_building(m.building)
		if b == null:
			bot.economy.request_tech(m.building)
			continue
		for u: Entity in bot.snap.fighters:
			if u.type_id == m.from_unit and not bot.army.is_reserved(u) and Fixed.dist(u.position, home) <= EVOLVE_RANGE \
					and u.hp * 100 >= bot.world.max_hp(u) * 60 and bot.mutation_error(u, b, m).is_empty():
				if not bot.can_afford(bot.mutation_cost(u, m)):
					break
				if bot.mutate(u, b, m):
					bot.army.release(u)
					return


# --- Hero ---

func _train_hero() -> void:
	if bot.economy.hero_done() or bot.budget() <= 0:
		return
	var altar_type: String = bot.economy.altar_type()
	for b: Entity in bot.snap.buildings:
		# The first hero comes from the main base, later ones from the altar.
		var at_base: bool = (bot.world.data.buildings[b.type_id] as GameData.BuildingDef).base_tier > 0
		if (b.type_id != altar_type and not at_base) or b.constructing:
			continue
		var bd: GameData.BuildingDef = bot.world.data.buildings[b.type_id]
		for h: String in bd.produces:
			if bot.world.data.heroes.has(h) and bot.train(b, h, true):
				return
		if not at_base:
			return


func _revive_hero() -> void:
	if bot.budget() <= 0:
		return
	var w = bot.world
	for r in w.heroes.heroes_of(bot.player):
		if not r.dead or r.altar_id >= 0:
			continue
		for b: Entity in bot.snap.buildings:
			if b.constructing or not (w.data.buildings[b.type_id] as GameData.BuildingDef).produces.has(r.type_id):
				continue
			if not (w.data.buildings[b.type_id] as GameData.BuildingDef).has_tag(GameData.TAG_ALTAR):
				continue
			var cost: Dictionary = w.heroes.revive_cost(r)
			if bot.revive(b, r.type_id, cost):
				bot.last_action = "Reviving the hero"
			else:
				# Revive comes before new units: hold the money for it.
				bot.soft_reserve = cost.duplicate()
			return


## Watchdog: spend floating money on anything useful right now (a worker,
## else any fighter a finished building can make). True if it spent.
func spend_any() -> bool:
	for hall: Entity in bot.economy._finished_halls():
		if hall.production.is_empty() and bot.train(hall, bot.economy.worker_type, true):
			return true
	if bot.snap.workers.size() <= 3:
		return false
	for role: String in _by_role:
		for m: GameData.MutationDef in options_for(role):
			var b := _free_building(m.building)
			if b == null or not bot.mutation_missing(m).is_empty():
				continue
			for u: Entity in bot.economy.pick_workers(1, b.position):
				if bot.mutate(u, b, m):
					return true
	return false


## Every building that makes a unit for the plan's roles, sorted.
func all_buildings() -> Array[String]:
	var out: Array[String] = []
	for role: String in _by_role:
		for m: GameData.MutationDef in _by_role[role]:
			if not out.has(m.building):
				out.append(m.building)
	out.sort()
	return out
