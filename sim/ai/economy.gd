## Economy manager: trains workers toward a target, keeps every worker
## gathering (food and minerals balanced by what the bank lacks), runs the
## build order from data (data/ai/plans), and builds what the game needs on
## top of it: supply before it blocks, tech the army plan asks for, towers,
## more mutation buildings when money floats, and expansions. Buildings get
## a crew (cooperative building) sized from the plan and the building's limits.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Placement = preload("placement.gd")

## Resource nodes within this of a drop-off belong to that base.
const BASE_NODE_RANGE := 16 * Fixed.SCALE
## Resource nodes this close together form one expansion site.
const CLUSTER_RANGE := 12 * Fixed.SCALE
## Clusters this close to a start location are someone's main base.
const MAIN_RANGE := 20 * Fixed.SCALE
## Workers kept in production per town hall (Easy queues one).
const QUEUE_DEPTH := 2
## Money floating above this builds another mutation building.
const FLOAT_MINERALS := 450

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
var placement := Placement.new()
var worker_type := ""
## Building type -> true: tech the production manager needs.
var tech_requests: Dictionary = {}
## Extra towers wanted after raids (the army raises it).
var tower_bonus := 0
## Expansion sites: [{"pos": centroid, "nodes": [ids]}], nearest first.
var expansions: Array[Dictionary] = []
## Unit ids the army or scouting has borrowed (not gatherers right now).
var borrowed: Dictionary = {}
var _supply_type := ""
var _tower_type := ""
var _hall_type := ""
var _food_turn := true


func _init(b) -> void:
	_bot_ref = weakref(b)
	var w = b.world
	var f: GameData.FactionDef = w.data.factions.get(b.faction)
	worker_type = f.worker if f != null else ""
	_supply_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool: return d.role == "supply" or d.has_tag("supply"))
	_tower_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool: return d.role == "defense" and d.weapon != null)
	_hall_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool: return d.has_tag("townhall"))
	_find_expansions()


## The cheapest buildable faction building matching `pred` ("" if none).
func _cheapest_with(pred: Callable) -> String:
	var best := ""
	var best_c := 1 << 30
	var ids: Array = bot.world.data.buildings.keys()
	ids.sort()
	for id: String in ids:
		var d: GameData.BuildingDef = bot.world.data.buildings[id]
		if d.faction != bot.faction or d.build_ticks <= 0 or not available(id) or not pred.call(d):
			continue
		var c := int(d.cost.get("food", 0)) + int(d.cost.get("minerals", 0))
		if c < best_c:
			best = id
			best_c = c
	return best


## Content the bot's species may use.
func available(content_id: String) -> bool:
	return bot.world.data.available_to_species(content_id, bot.species)


func _find_expansions() -> void:
	var w = bot.world
	var nodes: Array[Entity] = []
	for e: Entity in w.entities():
		if e.alive and e.kind == Entity.Kind.RESOURCE:
			nodes.append(e)
	var clusters: Array[Dictionary] = []
	for n in nodes:
		var joined := false
		for c: Dictionary in clusters:
			if Fixed.dist(c["pos"], n.position) <= CLUSTER_RANGE:
				(c["nodes"] as Array).append(n.id)
				var k: int = (c["nodes"] as Array).size()
				c["pos"] = (c["pos"] * (k - 1) + n.position) / k
				joined = true
				break
		if not joined:
			clusters.append({"pos": n.position, "nodes": [n.id]})
	for c: Dictionary in clusters:
		if Fixed.dist(c["pos"], bot.start) <= MAIN_RANGE or Fixed.dist(c["pos"], bot.enemy_start) <= MAIN_RANGE:
			continue
		c["d"] = Fixed.dist(c["pos"], bot.start)
		expansions.append(c)
	expansions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["d"] < b["d"] or (a["d"] == b["d"] and a["pos"].x < b["pos"].x))


func think() -> void:
	bot.soft_reserve.clear()
	_release_borrowed()
	_train_workers()
	_gather()
	_crew_sites()
	_build()


# --- Workers ---

func worker_target() -> int:
	var p: Dictionary = bot.personality
	var bases := maxi(1, _finished_halls().size())
	var t := mini(int(p["workers_per_base"]) * bases, int(p["max_workers"]))
	t = t * int(bot.difficulty["economy_percent"]) / 100
	# Workers are also the army's raw material: keep a few spare to mutate.
	return t + production_buffer()


func production_buffer() -> int:
	return 0 if bot.snap.supply_used >= bot.world.max_supply - 6 else 3


func worker_count() -> int:
	var n := int(bot.snap.unit_count.get(worker_type, 0))
	for b: Entity in bot.snap.buildings:
		n += b.production.count(worker_type)
	return n


func _finished_halls() -> Array[Entity]:
	var out: Array[Entity] = []
	for b: Entity in bot.snap.townhalls(bot.world):
		if not b.constructing:
			out.append(b)
	return out


func _train_workers() -> void:
	if worker_count() >= worker_target():
		return
	var depth := 1 if int(bot.difficulty["think_ticks"]) >= 30 else QUEUE_DEPTH
	for hall: Entity in _finished_halls():
		if hall.production.size() < depth and (bot.world.data.buildings[hall.type_id] as GameData.BuildingDef).produces.has(worker_type):
			bot.train(hall, worker_type)


# --- Gathering ---

## Nodes that belong to one of the bot's bases.
func base_nodes() -> Array[Entity]:
	var out: Array[Entity] = []
	var drops: Array[Entity] = bot.snap.dropoffs(bot.world)
	for n: Entity in bot.snap.resources:
		for d in drops:
			if Fixed.dist(n.position, d.position) <= BASE_NODE_RANGE:
				out.append(n)
				break
	return out


func _slots(n: Entity) -> int:
	if bot.world.has_method("_slot_count"):
		return int(bot.world._slot_count(n))
	return 3


## Workers free to be given a job (not building, scouting, mutating or on loan).
func is_free(u: Entity) -> bool:
	return bot.commandable(u) and not borrowed.has(u.id) and not bot.busy_unit(u.id) \
		and u.order != Entity.Order.BUILD and u.order != Entity.Order.MUTATE


func _gather() -> void:
	var nodes := base_nodes()
	if nodes.is_empty():
		return
	var node_load := {}
	var by_kind := {"food": 0, "minerals": 0}
	for u: Entity in bot.snap.workers:
		if u.order == Entity.Order.GATHER:
			node_load[u.target_id] = int(node_load.get(u.target_id, 0)) + 1
			var n: Entity = bot.world.get_entity(u.target_id)
			if n != null:
				by_kind[n.resource_kind] = int(by_kind.get(n.resource_kind, 0)) + 1
	var food_pct := food_share()
	for u: Entity in bot.snap.workers:
		if bot.budget() <= 0:
			return
		if u.order != Entity.Order.IDLE or not is_free(u):
			continue
		var total: int = by_kind["food"] + by_kind["minerals"] + 1
		var want := "food" if by_kind["food"] * 100 < food_pct * total else "minerals"
		var node := _pick_node(u, nodes, node_load, want)
		if node == null:
			node = _pick_node(u, nodes, node_load, "minerals" if want == "food" else "food")
		if node != null and bot.gather(u, node):
			node_load[node.id] = int(node_load.get(node.id, 0)) + 1
			by_kind[node.resource_kind] = int(by_kind[node.resource_kind]) + 1
	# Rebalance one worker per think when the split is off by more than two.
	var gatherers: int = by_kind["food"] + by_kind["minerals"]
	if gatherers > 4 and bot.budget() > 0:
		var want_food := gatherers * food_pct / 100
		var off: int = by_kind["food"] - want_food
		if absi(off) > 2:
			var from_kind := "food" if off > 0 else "minerals"
			var to_kind := "minerals" if off > 0 else "food"
			for u: Entity in bot.snap.workers:
				if u.order == Entity.Order.GATHER and is_free(u) and u.carry_amount == 0:
					var n: Entity = bot.world.get_entity(u.target_id)
					if n != null and n.resource_kind == from_kind:
						var dest := _pick_node(u, nodes, node_load, to_kind)
						if dest != null:
							bot.gather(u, dest)
						break


## Food share of gatherers (percent): leans toward whatever the bank lacks.
func food_share() -> int:
	var food: int = bot.available("food", true)
	var minerals: int = bot.available("minerals", true)
	var pct := 45
	if food > minerals + 200:
		pct = 30
	elif minerals > food + 200:
		pct = 62
	return pct


func _pick_node(u: Entity, nodes: Array[Entity], node_load: Dictionary, kind: String) -> Entity:
	var best: Entity = null
	var best_score := 1 << 40
	for n in nodes:
		if n.resource_kind != kind or not (bot.unit_def(u) as GameData.UnitDef).can_gather(kind):
			continue
		var over := int(node_load.get(n.id, 0)) - _slots(n)
		var score := Fixed.dist(u.position, n.position) + maxi(0, over + 1) * 40 * Fixed.SCALE
		if score < best_score:
			best_score = score
			best = n
	return best


## Up to `n` free workers for a job near `pos`: gatherers not carrying
## first, nearest first.
func pick_workers(n: int, pos: Vector2i) -> Array[Entity]:
	var cands: Array = []
	for u: Entity in bot.snap.workers:
		if not is_free(u):
			continue
		var d := Fixed.dist(u.position, pos)
		if u.carry_amount > 0:
			d += 6 * Fixed.SCALE
		cands.append([d, u.id, u])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array[Entity] = []
	for c: Array in cands:
		if out.size() >= n:
			break
		out.append(c[2])
	return out


## Units the army or a scout borrowed come back to gathering once idle again.
func _release_borrowed() -> void:
	for id: int in borrowed.keys():
		var u: Entity = bot.world.get_entity(id)
		if u == null or (u.order == Entity.Order.IDLE and int(borrowed[id]) < bot.world.tick):
			borrowed.erase(id)


func borrow(u: Entity, until_tick: int) -> void:
	borrowed[u.id] = until_tick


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
	if _need_supply() and _try_build(_supply_type, 1, false):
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
		if not altar.is_empty() and owned(altar) == 0:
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
	if _halls_owned() < 2 + bot.seconds() / 600 and (bot.snap.supply_used >= int(p["expand_supply"]) or _main_running_dry()):
		if _expand():
			return
	# More mutation buildings when money floats.
	if bot.available("minerals") > FLOAT_MINERALS and bot.available("food") > 150:
		var extra: String = bot.production.most_wanted_building()
		if not extra.is_empty() and owned(extra) < 1 + _finished_halls().size():
			_try_build(extra, 0, false)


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
		var def: GameData.BuildingDef = bot.world.data.buildings[_hall_type]
		if not bot.can_afford(def.cost, true):
			bot.soft_reserve = def.cost.duplicate()
			return true
		var pos: Variant = placement.find(bot.world, bot.player, _hall_type, c["pos"], c["pos"], [], _planned(),
			[5, 6, 7, 8, 9, 10])
		if pos == null:
			continue
		var workers := pick_workers(def.workers_required + 1, pos)
		if workers.size() < def.workers_required:
			return false
		return bot.build(workers, _hall_type, pos)
	return false


## An expansion already has a town hall (anyone's) near it.
func _taken(c: Dictionary) -> bool:
	for e: Entity in bot.world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner >= 0 and Fixed.dist(e.position, c["pos"]) <= 12 * Fixed.SCALE:
			if (bot.world.data.buildings[e.type_id] as GameData.BuildingDef).has_tag("townhall"):
				if e.owner == bot.player or bot.perception.sees(e.position) or bot.perception.buildings.has(e.id):
					return true
	for j: Dictionary in bot.jobs_of_kind("build"):
		if Fixed.dist(j["pos"], c["pos"]) <= 12 * Fixed.SCALE:
			return true
	return false


func request_tech(type_id: String) -> void:
	if not type_id.is_empty() and available(type_id):
		tech_requests[type_id] = true
