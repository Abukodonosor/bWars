## Economy, building half (extends economy_workers.gd): runs the build order
## from data (data/ai/plans) and builds what the game needs on top of it:
## supply before it blocks, feeders next to far fields, tech the army plan
## asks for, towers, more mutation buildings when money floats, and
## expansions. Buildings get a crew sized from the plan and the building.
extends "economy_workers.gd"

const BaseRebuild = preload("base_rebuild.gd")

func think() -> void:
	bot.soft_reserve.clear()
	_release_borrowed()
	_train_workers()
	_gather()
	_crew_sites()
	_build()


# --- Construction ---

## Sites short of their required crew get workers sent to them.
func _crew_sites() -> void:
	for site: Entity in bot.snap.sites:
		if bot.budget() <= 0:
			return
		var def: GameData.BuildingDef = bot.world.data.buildings[site.type_id]
		var crew := 0
		var walking := 0
		for u: Entity in bot.snap.workers:
			if u.order != Entity.Order.BUILD:
				continue
			if u.target_id == site.id:
				crew += 1
			elif u.target_id < 0 and u.build_type == site.type_id and u.target_pos == site.position:
				# Founding crew still on the way: it will take a slot on arrival.
				walking += 1
		var short := def.workers_required - crew - walking
		var free := site.build_slots.count(-1) - walking
		if short > 0 and free > 0:
			bot.join_build(pick_workers(mini(short, free), site.position), site)


## Placed or ordered count of a building type (sites and walking builders too).
func owned(type_id: String) -> int:
	var n := int(bot.snap.building_count.get(type_id, 0))
	for j: Dictionary in bot.jobs_of_kind("build"):
		if j["type"] == type_id:
			n += 1
	return n


func _planned() -> Array:
	var out: Array = []
	for j: Dictionary in bot.jobs_of_kind("build"):
		out.append([j["pos"], (bot.world.data.buildings[j["type"]] as GameData.BuildingDef).half_extents])
	return out


func _build() -> void:
	if worker_type.is_empty():
		return
	if BaseRebuild.run(self):
		return
	if _need_supply() and _try_build(_supply_type, 1, false):
		return
	if _feeder_for_far_field() or (Expansion.has_sites(bot) and Expansion.due(bot, false) and _expand()):
		return
	var step := current_step()
	if not step.is_empty() and _run_step(step):
		return
	_dynamic_builds()


## The first build-order step not yet done, or {} when the order is finished.
func current_step() -> Dictionary:
	var counts := {}
	for step: Dictionary in bot.plan["build_order"]:
		if step.has("build"):
			var id := str(step["build"])
			counts[id] = int(counts.get(id, 0)) + 1
			if not available(id):
				continue
			var want := int(step.get("count", counts[id]))
			if owned(id) < want:
				var s := step.duplicate()
				s["want"] = want
				return s
		elif step.has("hero"):
			if not hero_done():
				return step
		elif step.has("expand"):
			if _halls_owned() < 2:
				return step
	return {}


func hero_done() -> bool:
	if not bot.world.heroes.heroes_of(bot.player).is_empty():
		return true
	for b: Entity in bot.snap.buildings:
		for u: String in b.production:
			if bot.world.data.heroes.has(u):
				return true
	return altar_type().is_empty()


## The faction's altar (trains heroes), "" if it has none.
func altar_type() -> String:
	for id: String in bot.world.data.buildings:
		var d: GameData.BuildingDef = bot.world.data.buildings[id]
		if d.faction == bot.faction and d.has_tag(GameData.TAG_ALTAR) and available(id):
			return id
	return ""


func _halls_owned() -> int:
	return owned(_hall_type) if not _hall_type.is_empty() else 0


## Runs a build-order step. True when it used this think (placed, or is
## saving money for it).
func _run_step(step: Dictionary) -> bool:
	if bot.snap.supply_used < int(step.get("supply", 0)):
		return false
	if step.has("hero"):
		# Production trains the hero; the altar comes from an earlier step.
		var altar := altar_type()
		# The main base summons the first hero; the altar is for the second.
		if not altar.is_empty() and owned(altar) == 0 and not _base_summons():
			return _try_build(altar, 2, true)
		return false
	if step.has("expand"):
		return _expand()
	return _try_build(str(step["build"]), int(step.get("crew", 0)), true)


## Places `type_id` with a crew. With `save`, sets the money aside while it
## cannot be afforded (production waits for it). Returns true when it acted.
func _try_build(type_id: String, crew: int, save: bool) -> bool:
	if type_id.is_empty():
		return false
	var w = bot.world
	var def: GameData.BuildingDef = w.data.buildings[type_id]
	var missing: Array[String] = w.missing_requirements(bot.player, type_id)
	if not missing.is_empty():
		for m: String in missing:
			if owned(m) == 0:
				return _try_build(m, 0, save)
		return false
	if not bot.can_afford(def.cost, true):
		if save:
			bot.soft_reserve = def.cost.duplicate()
		return save
	if bot.budget() <= 0:
		return true
	var pos: Variant = spot_for(type_id)
	if pos == null:
		return false
	crew = clampi(crew if crew > 0 else def.workers_required, def.workers_required, def.workers_max)
	var workers := pick_workers(crew, pos)
	if workers.size() < def.workers_required:
		return false
	return bot.build(workers, type_id, pos)


## Where a building of this type goes: towers toward the rally point, the
## rest on the far side of the base from the enemy.
func spot_for(type_id: String) -> Variant:
	var def: GameData.BuildingDef = bot.world.data.buildings[type_id]
	# An in-place upgrade (main base tier 2, termite cathedral levels) is
	# built over the finished building it upgrades.
	if not def.upgrades_from.is_empty():
		for e in bot.world.entities():
			if e.alive and e.owner == bot.player and e.type_id == def.upgrades_from and not e.constructing:
				return e.position
		return null
	var base: Vector2i = bot.snap.main_base(bot.world, bot.start)
	var anchor: Vector2i
	if def.role == "defense":
		anchor = bot.terrain.rally
		var to_rally := Fixed.dist(base, anchor)
		if to_rally > 14 * Fixed.SCALE:
			anchor = base + bot.toward(base, anchor, 12 * Fixed.SCALE)
	else:
		anchor = base + bot.toward(bot.enemy_start, base, 9 * Fixed.SCALE)
	return placement.find(bot.world, bot.player, type_id, base, anchor, base_nodes(), _planned())


func _need_supply() -> bool:
	if _supply_type.is_empty():
		return false
	var s = bot.snap
	if s.supply_cap >= bot.world.max_supply:
		return false
	var pending := 0
	for site: Entity in s.sites:
		pending += (bot.world.data.buildings[site.type_id] as GameData.BuildingDef).supply
	for j: Dictionary in bot.jobs_of_kind("build"):
		pending += (bot.world.data.buildings[j["type"]] as GameData.BuildingDef).supply
	var producers: int = _finished_halls().size() + int(bot.production.producer_count()) / 2
	var margin: int = int(bot.difficulty["supply_margin"]) + producers
	return s.supply_used + bot.reserved_supply() + margin >= s.supply_cap + pending


func _dynamic_builds() -> void:
	# Tech the army plan needs.
	var ids := tech_requests.keys()
	ids.sort()
	for id: String in ids:
		if owned(id) > 0:
			tech_requests.erase(id)
			continue
		if _try_build(id, 3, true):
			return
	# Towers.
	if not _tower_type.is_empty() and bot.snap.supply_used >= 12:
		var want := int(bot.personality["towers"]) * mini(2, maxi(1, _finished_halls().size())) + tower_bonus
		if owned(_tower_type) < want and _try_build(_tower_type, 0, false):
			return
	# Expansion.
	var p: Dictionary = bot.personality
	var early: bool = bot.snap.supply_used >= int(p["expand_supply"]) or _main_running_dry()
	if Expansion.due(bot, early) if Expansion.has_sites(bot) else (_halls_owned() < 2 + bot.seconds() / 600 and early):
		if _expand():
			return
	# More mutation buildings when money floats.
	if bot.available("minerals") > FLOAT_MINERALS and bot.available("food") > 150:
		var extra: String = bot.production.most_wanted_building()
		if not extra.is_empty() and owned(extra) < 1 + _finished_halls().size():
			_try_build(extra, 0, false)


## A feeder (a drop-off) next to gathered nodes that are a long walk from
## every drop-off; also the first feeder once the base is going.
func _feeder_for_far_field() -> bool:
	if _feeder_type.is_empty() or bot.snap.supply_used < 6:
		return false
	var drops: Array[Entity] = bot.snap.dropoffs(bot.world)
	for n: Entity in base_nodes():
		var near := false
		for d in drops:
			if Fixed.dist(d.position, n.position) <= FAR_FIELD:
				near = true
				break
		for j: Dictionary in bot.jobs_of_kind("build"):
			if Fixed.dist(j["pos"], n.position) <= FAR_FIELD:
				near = true
		for site: Entity in bot.snap.sites:
			if Fixed.dist(site.position, n.position) <= FAR_FIELD:
				near = true
		if near:
			continue
		var def: GameData.BuildingDef = bot.world.data.buildings[_feeder_type]
		if not bot.can_afford(def.cost, true):
			bot.soft_reserve = def.cost.duplicate()
			return true
		var home: Vector2i = bot.snap.main_base(bot.world, bot.start)
		var pos: Variant = placement.find(bot.world, bot.player, _feeder_type, n.position,
			n.position + bot.toward(n.position, home, 4 * Fixed.SCALE), [], _planned(), [4, 5, 6, 7, 8])
		if pos == null:
			continue
		var ws := pick_workers(clampi(2, def.workers_required, def.workers_max), pos)
		return ws.size() >= def.workers_required and bot.build(ws, _feeder_type, pos)
	# One feeder per base for its income, once the build order is under way.
	if owned(_feeder_type) < _finished_halls().size() and bot.snap.supply_used >= 16:
		return _try_build(_feeder_type, 0, false)
	return false


func _main_running_dry() -> bool:
	var left := 0
	var total := 0
	for n: Entity in base_nodes():
		left += n.resource_amount
		total += n.resource_max
	return total == 0 or left * 100 < total * 35


## Takes the nearest free expansion; asks the army to clear guards first.
func _expand() -> bool:
	if _hall_type.is_empty() or bot.budget() <= 0:
		return false
	for c: Dictionary in expansions:
		if _taken(c):
			continue
		# Guarded: the army clears it first (if the personality creeps).
		for camp: Dictionary in bot.perception.creep_camps():
			if Fixed.dist(camp["pos"], c["pos"]) <= 14 * Fixed.SCALE:
				bot.army.request_clear(camp["pos"])
				return false
		# On maps with sites the colony anchor (feeder) founds the base, in the site ring.
		var type := Expansion.anchor_type(bot, _feeder_type, _hall_type)
		var def: GameData.BuildingDef = bot.world.data.buildings[type]
		if not bot.can_afford(def.cost, true):
			bot.soft_reserve = def.cost.duplicate()
			return true
		var pos: Variant = placement.find(bot.world, bot.player, type, c["pos"], c["pos"], [], _planned(),
			Expansion.ANCHOR_RINGS if type != _hall_type else [5, 6, 7, 8, 9, 10])
		if pos == null:
			continue
		var workers := pick_workers(def.workers_required + 1, pos)
		if workers.size() < def.workers_required:
			return false
		return bot.build(workers, type, pos)
	return false


## An expansion already has a town hall (anyone's) near it.
func _taken(c: Dictionary) -> bool:
	for e: Entity in bot.world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner >= 0 and Fixed.dist(e.position, c["pos"]) <= 12 * Fixed.SCALE:
			var bd: GameData.BuildingDef = bot.world.data.buildings[e.type_id]
			if bd.has_tag("townhall") or (bd.is_dropoff() and Expansion.has_sites(bot)):
				if e.owner == bot.player or bot.perception.sees(e.position) or bot.perception.buildings.has(e.id):
					return true
	for j: Dictionary in bot.jobs_of_kind("build"):
		if Fixed.dist(j["pos"], c["pos"]) <= 12 * Fixed.SCALE:
			return true
	return false


func request_tech(type_id: String) -> void:
	if not type_id.is_empty() and available(type_id):
		tech_requests[type_id] = true


## Watchdog: nothing is being made and money floats; build something useful
## (supply when close to the cap, else another production building, else a
## tower).
func build_anything() -> void:
	var s = bot.snap
	if s.supply_cap < bot.world.max_supply and s.supply_used + 6 >= s.supply_cap and _try_build(_supply_type, 1, false):
		return
	var extra: String = bot.production.most_wanted_building()
	if not extra.is_empty() and _try_build(extra, 0, false):
		return
	for id: String in bot.production.all_buildings():
		if owned(id) == 0 and _try_build(id, 0, false):
			return
	_try_build(_tower_type, 0, false)


## True when a finished own main base can summon a hero (the first one).
func _base_summons() -> bool:
	for b: Entity in bot.snap.buildings:
		var d: GameData.BuildingDef = bot.world.data.buildings[b.type_id]
		if d.base_tier > 0 and not b.constructing and d.produces.any(func(u: String) -> bool:
				return bot.world.data.heroes.has(u)):
			return true
	return false
