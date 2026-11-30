## Economy, site half (extends economy_workers.gd; economy.gd extends this):
## what the bot owns and has planned, build spots, supply need, the altar and
## hero step, and picking expansion sites.
extends "economy_workers.gd"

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


## True when a finished own main base can summon a hero (the first one).
func _base_summons() -> bool:
	for b: Entity in bot.snap.buildings:
		var d: GameData.BuildingDef = bot.world.data.buildings[b.type_id]
		if d.base_tier > 0 and not b.constructing and d.produces.any(func(u: String) -> bool:
				return bot.world.data.heroes.has(u)):
			return true
	return false
