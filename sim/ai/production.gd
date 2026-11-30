## Production and mutation manager: turns workers into the army the plan asks
## for (army share by role, data/ai/plans), evolves fighters further where the
## data offers it (soldier -> major, and any fighter mutation the evolution
## system adds), trains the hero and revives it when it falls.
##
## Unit choice is by role, from tags (AiData.role_of), so new roster units
## join the plan without code: the plan's "prefer" list goes first, then any
## unit of that role the bot's species can make.
extends "production_base.gd"

func think() -> void:
	_revive_hero()
	_train_hero()
	_mutate_workers()
	_evolve_fighters()


# --- Army composition ---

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
