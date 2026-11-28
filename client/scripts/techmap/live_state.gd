## Node states of a graph_model graph for one player in a running match:
## owned (bright, with a count), making (in production or construction),
## ready (buildable or startable now) and locked (with the reason). Reads the
## World, never changes it. The menu has no World: every node is "static".
##
##   var st := LiveState.compute(world, player, graph)
##   st["ant_major"] -> {"state": "locked", "why": "Requires Caste Chamber", "count": 0, "making": 0}
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const EvolutionTree = preload("res://sim/evolution_tree.gd")
const GraphModel = preload("graph_model.gd")

const STATES: Array[String] = ["owned", "making", "ready", "locked", "static"]


static func static_states(g: Dictionary) -> Dictionary:
	var out := {}
	for id: String in g["nodes"]:
		out[id] = {"state": "static", "why": "", "count": 0, "making": 0}
	return out


static func compute(world: World, player: int, g: Dictionary) -> Dictionary:
	if world == null:
		return static_states(g)
	var counts := {}
	var making := {}
	for e: Entity in world.entities():
		if e.owner != player:
			continue
		if e.kind == Entity.Kind.BUILDING and e.constructing:
			making[e.type_id] = int(making.get(e.type_id, 0)) + 1
			continue
		counts[e.type_id] = int(counts.get(e.type_id, 0)) + 1
		if e.is_unit() and (e.mutating or e.order == Entity.Order.MUTATE) and not e.mutation_to.is_empty():
			making[e.mutation_to] = int(making.get(e.mutation_to, 0)) + 1
		elif e.kind == Entity.Kind.BUILDING:
			for p in e.production:
				making[p] = int(making.get(p, 0)) + 1
	var rules_state: Dictionary = world.mutation_rules.state_for(player)
	var owned: Array = rules_state["buildings"]
	var research: Array = rules_state["research"]
	var tree := EvolutionTree.new(world.data)
	var wallet: Dictionary = world.players[player] if player < world.players.size() else {}
	var out := {}
	var nodes: Dictionary = g["nodes"]
	# Steps and buildings first: units and heroes take their state from them.
	for id: String in nodes:
		var n: Dictionary = nodes[id]
		var why := ""
		match n["kind"]:
			"building":
				why = _missing(world.data, n.get("requires", []), owned)
			"step":
				why = tree.locked_reason(id, rules_state)
			"upgrade":
				why = "Planned: upgrade research is not in the game yet" if n.get("planned", false) \
					else ("" if owned.has(n["building"]) else "Requires %s" % _bname(world.data, n["building"]))
			_:
				continue
		out[id] = _entry(id, why, counts, making, wallet, n)
		if n["kind"] == "upgrade" and research.has(id):
			out[id]["state"] = "owned"
	for id: String in nodes:
		if out.has(id):
			continue
		var why := _unit_reason(g, id, out, owned, world.data)
		out[id] = _entry(id, why, counts, making, wallet, nodes[id])
	return out


static func _entry(id: String, why: String, counts: Dictionary, making: Dictionary, wallet: Dictionary,
		n: Dictionary) -> Dictionary:
	var c: int = counts.get(id, 0)
	var mk: int = making.get(id, 0)
	var st := "owned" if c > 0 else ("making" if mk > 0 else ("ready" if why.is_empty() else "locked"))
	var note := ""
	if st == "ready" or st == "owned":
		note = _short(wallet, n.get("cost", {}))
	return {"state": st, "why": why, "count": c, "making": mk, "note": note}


## A unit or hero is reachable when any way into it is not locked.
static func _unit_reason(g: Dictionary, id: String, out: Dictionary, owned: Array, data: GameData) -> String:
	var first := ""
	var any := false
	for e: Dictionary in g["edges"]:
		if e["to"] != id or not (e["kind"] in ["output", "train", "hire"]):
			continue
		any = true
		var src: String = e["from"]
		var why := ""
		if e["kind"] == "output":
			why = str(out.get(src, {}).get("why", ""))
		elif not owned.has(src):
			why = "Requires %s" % _bname(data, src)
		if why.is_empty():
			return ""
		if first.is_empty():
			first = why
	return first if any else ""


static func _missing(data: GameData, requires: Array, owned: Array) -> String:
	for r: String in requires:
		if data.buildings.has(r) and not owned.has(r):
			return "Requires %s" % _bname(data, r)
	return ""


static func _short(wallet: Dictionary, cost: Dictionary) -> String:
	var short: Array[String] = []
	for r: String in ["food", "minerals"]:
		if int(wallet.get(r, 0)) < int(cost.get(r, 0)):
			short.append(r)
	return "" if short.is_empty() else "Not enough %s right now" % " and ".join(short)


static func _bname(data: GameData, id: String) -> String:
	var b: GameData.BuildingDef = data.buildings.get(id)
	return b.name if b != null else id
