## Economy, worker half: trains workers toward a target, keeps every worker
## gathering (food and minerals balanced by what the bank lacks), lends
## workers to jobs. economy_sites.gd extends this (economy.gd extends that) with construction.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Placement = preload("placement.gd")
const Expansion = preload("expansion.gd")

## Resource nodes within this of a drop-off belong to that base.
const BASE_NODE_RANGE := 30 * Fixed.SCALE
## Resource nodes this close together form one expansion site.
const CLUSTER_RANGE := 12 * Fixed.SCALE
## Clusters this close to a start location are someone's main base.
const MAIN_RANGE := 32 * Fixed.SCALE
## Workers kept in production per town hall (Easy queues one).
const QUEUE_DEPTH := 2
## Gathered nodes further than this from a drop-off get a feeder.
const FAR_FIELD := 10 * Fixed.SCALE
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
var _feeder_type := ""


func _init(b) -> void:
	_bot_ref = weakref(b)
	var w = b.world
	var f: GameData.FactionDef = w.data.factions.get(b.faction)
	worker_type = f.worker if f != null else ""
	_supply_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool: return d.role == "supply" or d.has_tag("supply"))
	_tower_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool: return d.role == "defense" and d.weapon != null)
	_hall_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool: return d.has_tag("townhall"))
	_feeder_type = _cheapest_with(func(d: GameData.BuildingDef) -> bool:
		return d.role == "economy" and d.is_dropoff() and not d.has_tag("townhall"))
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
	if Expansion.has_sites(bot):  # the map's sites, else node clusters below
		expansions.assign(Expansion.sites_as_expansions(bot))
		return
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


# --- Workers ---

func worker_target() -> int:
	var p: Dictionary = bot.personality
	var bases := maxi(1, maxi(_finished_halls().size(), Expansion.colonies(bot)))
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

## Nodes that belong to one of the bot's bases: within BASE_NODE_RANGE of an
## own drop-off and closer to it than to the enemy start. With none, the field
## nearest the main base (a feeder then goes up next to it).
func base_nodes() -> Array[Entity]:
	var out: Array[Entity] = []
	var drops: Array[Entity] = bot.snap.dropoffs(bot.world)
	for n: Entity in bot.snap.resources:
		for d in drops:
			var dd := Fixed.dist(n.position, d.position)
			if dd <= BASE_NODE_RANGE and dd < Fixed.dist(n.position, bot.enemy_start):
				out.append(n)
				break
	if out.is_empty():
		out = nearest_field(bot.snap.main_base(bot.world, bot.start))
	return out


## Nodes of the field nearest `p` (within CLUSTER_RANGE of the nearest node).
func nearest_field(p: Vector2i) -> Array[Entity]:
	var out: Array[Entity] = []
	var first: Entity = null
	var best := 1 << 40
	for n: Entity in bot.snap.resources:
		var d := Fixed.dist(p, n.position)
		if d < best:
			best = d
			first = n
	if first == null:
		return out
	for n: Entity in bot.snap.resources:
		if Fixed.dist(n.position, first.position) <= CLUSTER_RANGE:
			out.append(n)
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


