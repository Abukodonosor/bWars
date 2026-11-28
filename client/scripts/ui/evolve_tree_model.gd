## Data for the Evolve side panel (evolve_panel.gd), pure so it is testable
## headless: the selected unit's form at the top, its next steps (live: cost,
## building, inputs, experience bars, locked reason; from EvolutionLogic.options)
## and the steps after those (from sim/evolution_tree.gd, locked until the
## earlier step is taken), tier by tier down to the final forms.
##   {"type", "name", "count", "tiers": [[node]], "links": [[from_key, to_key]]}
##   node: {"key", "mutation", "to", "title", "cost", "building", "needs",
##          "rows": [{label, have, need}], "rank", "max_rank", "why",
##          "state": "current" | "ready" | "locked" | "later"}
extends RefCounted

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const EvolutionTree = preload("res://sim/evolution_tree.gd")
const EvolutionLogic = preload("evolution_logic.gd")
const Orders = preload("res://scripts/orders.gd")

## Rows below the current form (tier 1 is live, deeper ones are previews).
const MAX_DEPTH := 4
## Cap per row so a wide fork stays inside the panel.
const MAX_PER_TIER := 8


static func build(world: World, player: int, ids: Array[int], species: String) -> Dictionary:
	var own := Orders.own_units(world, player, ids, true)
	if own.is_empty():
		return {}
	var rep := world.get_entity(own[0])
	var same: Array[int] = []
	for id in own:
		if world.get_entity(id).type_id == rep.type_id:
			same.append(id)
	var ud: GameData.UnitDef = world.data.units[rep.type_id]
	var root := {"key": "root", "mutation": "", "to": rep.type_id, "title": world.evolution.display_name(rep),
		"cost": {}, "building": "", "needs": "", "rows": [], "rank": 0, "max_rank": 0, "why": "", "state": "current"}
	var out := {"type": rep.type_id, "name": ud.name, "count": same.size(), "tiers": [[root]], "links": []}
	var tier: Array = []
	for o: Dictionary in EvolutionLogic.options(world, player, same, species):
		if str(o["from_type"]) != rep.type_id or tier.size() >= MAX_PER_TIER:
			continue
		var m: GameData.MutationDef = o["mutation"]
		tier.append({"key": m.id, "mutation": m.id, "to": o["to_type"], "title": o["short"], "cost": o["cost"],
			"building": o["building_name"], "needs": o["needs"], "rows": o["rows"], "rank": m.rank,
			"max_rank": max_rank(world.data, m), "why": o["why"], "state": "ready" if o["ready"] else "locked",
			"ticks": m.ticks})
		out["links"].append(["root", m.id])
	var seen := {rep.type_id: true}
	var tree := EvolutionTree.new(world.data)
	while not tier.is_empty() and (out["tiers"] as Array).size() <= MAX_DEPTH:
		out["tiers"].append(tier)
		var next: Array = []
		for n: Dictionary in tier:
			seen[n["to"]] = true
		for n: Dictionary in tier:
			for e: Dictionary in tree.children(str(n["to"]), species):
				if seen.has(e["to"]) or next.size() >= MAX_PER_TIER or _has_key(next, e["mutation"]):
					continue
				var m: GameData.MutationDef = world.data.mutations[e["mutation"]]
				next.append({"key": m.id, "mutation": m.id, "to": e["to"], "title": world.data.units[e["to"]].name,
					"cost": e["cost"], "building": _bname(world.data, m.building), "needs": e["needs"], "rows": [],
					"rank": m.rank, "max_rank": max_rank(world.data, m), "ticks": m.ticks, "state": "later",
					"why": "Evolve into %s first" % world.data.units[n["to"]].name})
				out["links"].append([n["key"], m.id])
		tier = next
	return out


## Highest rung of the same-building ladder `m` sits on (0 = not a ladder).
static func max_rank(data: GameData, m: GameData.MutationDef) -> int:
	if m.rank <= 0:
		return 0
	var top := m.rank
	for o: GameData.MutationDef in data.mutations.values():
		if o.building == m.building and o.kind == m.kind and o.rank > top:
			top = o.rank
	return top


## Cheap signature of what the panel shows, so it rebuilds only on change.
static func signature(model: Dictionary) -> String:
	var s := str(model.get("type", "")) + ":" + str(model.get("count", 0))
	for tier: Array in model.get("tiers", []):
		for n: Dictionary in tier:
			s += "|%s%s%s" % [n["key"], n["state"], n["why"]]
			for r: Dictionary in n["rows"]:
				s += "%d/%d" % [r["have"], r["need"]]
	return s


static func _has_key(nodes: Array, key: String) -> bool:
	return nodes.any(func(n: Dictionary) -> bool: return n["key"] == key)


static func _bname(data: GameData, id: String) -> String:
	var b: GameData.BuildingDef = data.buildings.get(id)
	return b.name if b != null else id
