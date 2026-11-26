## The evolution tree, derived from data (never stored): nodes are unit
## types, edges are type mutations (building, cost, time, requirements).
## Infusions (keep the type, gain a building's traits and aspect) and the
## super form's ascension sit on top. Pure and deterministic (sorted ids
## everywhere), so the sim, the client's tree screen and the editor's graph
## draw the same thing. tools/validate.py and tools/gen_evolution_doc.py
## apply the same rules to the JSON.
##
##   var tree := EvolutionTree.new(data)
##   tree.roots("ants", "red_ants")            -> ["ant_worker"]
##   tree.children("ant_soldier")              -> edges out of the Soldier
##   tree.path_cost("ant_worker", "ant_major") -> {"path": [...], "cost": {...}, "ticks": n, "steps": 2}
##   tree.locked_reason("mut_ant_soldier_to_major", state) -> "Requires Evolution Spire"
##   tree.layout("ants", "")                   -> rows/columns for drawing
extends RefCounted

const GameData = preload("game_data.gd")
const Inputs = preload("mutation_inputs.gd")

## Deepest chain allowed (validator rule; the UI lays out this many rows).
const MAX_DEPTH := 6

var data: GameData


func _init(game_data: GameData) -> void:
	data = game_data


# --- Nodes and edges ---

## One edge as a dictionary (the UI and editor read these):
## {"mutation", "from", "to", "building", "cost", "ticks", "tier", "requires",
##  "requires_research", "requires_hero_level", "time_of_day", "kind"}
func edge(m: GameData.MutationDef) -> Dictionary:
	# A fusion draws from its primary source; "inputs"/"needs" list them all.
	return {"mutation": m.id, "from": Inputs.primary_source(data, m), "to": m.to_unit, "building": m.building,
		"inputs": m.inputs.duplicate(true), "needs": Inputs.needs_text(data, m),
		"cost": m.cost.duplicate(), "ticks": m.ticks, "tier": m.tier, "requires": m.requires.duplicate(),
		"requires_research": m.requires_research.duplicate(), "requires_hero_level": m.requires_hero_level,
		"time_of_day": m.time_of_day, "kind": m.kind}


## Type mutations available to a species ("" = base faction), sorted by id.
func mutations(faction: String = "", species: String = "") -> Array[GameData.MutationDef]:
	var out: Array[GameData.MutationDef] = []
	var keys := data.mutations.keys()
	keys.sort()
	for k: String in keys:
		var m: GameData.MutationDef = data.mutations[k]
		if not data.available_to_species(m.id, species) or not data.available_to_species(m.from_unit, species) \
				or not data.available_to_species(m.to_unit, species) or not data.available_to_species(m.building, species):
			continue
		var b: GameData.BuildingDef = data.buildings.get(m.building)
		if not faction.is_empty() and (b == null or b.faction != faction):
			continue
		out.append(m)
	return out


## Units in the faction/species tree: roots plus everything a mutation reaches.
func units(faction: String, species: String = "") -> Array[String]:
	var out: Array[String] = roots(faction, species)
	for m in mutations(faction, species):
		for u in [_src(m), m.to_unit]:
			if not out.has(u):
				out.append(u)
	out.sort()
	return out


## Units nothing mutates into: the faction's worker and units its buildings
## train directly. Heroes, hero forms and summons are not part of the tree.
func roots(faction: String, species: String = "") -> Array[String]:
	var out: Array[String] = []
	var f: GameData.FactionDef = data.factions.get(faction)
	if f != null and not f.worker.is_empty():
		out.append(f.worker)
	for b: GameData.BuildingDef in data.buildings.values():
		if b.faction != faction or not data.available_to_species(b.id, species):
			continue
		for u in b.produces:
			var ud: GameData.UnitDef = data.units.get(u)
			if ud != null and not ud.has_tag(GameData.TAG_HERO) and not out.has(u) and data.available_to_species(u, species):
				out.append(u)
	out.sort()
	return out


func children(unit_id: String, species: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in mutations("", species):
		if Inputs.primary_source(data, m) == unit_id or (m.from_unit.is_empty() and Inputs.accepts(data, m, unit_id)):
			out.append(edge(m))
	return out


func parents(unit_id: String, species: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in mutations("", species):
		if m.to_unit == unit_id:
			out.append(edge(m))
	return out


## Cheapest chain of mutations from one unit type to another: fewest steps,
## then lowest total cost, then mutation ids (deterministic). Returns
## {"path": [mutation ids], "cost": {res: n}, "ticks": total, "steps": n},
## {} when unreachable, and steps 0 when from == to.
func path_cost(from: String, to: String, species: String = "") -> Dictionary:
	if from == to:
		return {"path": [], "cost": {}, "ticks": 0, "steps": 0}
	# BFS by depth; at each depth keep the best path per unit.
	var best := {from: {"path": [], "cost": {}, "ticks": 0}}
	var frontier: Array[String] = [from]
	for depth in MAX_DEPTH * 2:
		var next := {}
		for u in frontier:
			for e in children(u, species):
				var to_u: String = e["to"]
				if best.has(to_u):
					continue
				var cand := _extend(best[u], e)
				if not next.has(to_u) or _better(cand, next[to_u]):
					next[to_u] = cand
		if next.is_empty():
			return {}
		var ks := next.keys()
		ks.sort()
		frontier.clear()
		for k: String in ks:
			best[k] = next[k]
			frontier.append(k)
		if best.has(to):
			var r: Dictionary = best[to]
			r["steps"] = (r["path"] as Array).size()
			return r
	return {}


## Type mutations the unit could start given the buildings the player owns
## (finished). Requirements other than buildings are left to locked_reason.
func available_mutations(unit_id: String, owned_buildings: Array, species: String = "") -> Array[GameData.MutationDef]:
	var out: Array[GameData.MutationDef] = []
	for m in mutations("", species):
		var fits := Inputs.accepts(data, m, unit_id) if m.from_unit.is_empty() else m.from_unit == unit_id
		if not fits or not owned_buildings.has(m.building):
			continue
		var ok := true
		for r in m.requires:
			if data.buildings.has(r) and not owned_buildings.has(r):
				ok = false
		if ok:
			out.append(m)
	return out


## Why a mutation (type, infusion or ascension) is locked for a player state,
## or "" when its requirements are met. state: {"buildings": [owned finished
## ids], "research": [ids], "hero_level": n, "phase": "day"|"night",
## "species": id}. Missing keys count as nothing owned / day / base.
func locked_reason(mutation_id: String, state: Dictionary) -> String:
	var m: GameData.MutationDef = data.any_mutation(mutation_id)
	if m == null:
		return "Unknown mutation"
	var owned: Array = state.get("buildings", [])
	var species: String = state.get("species", "")
	if not data.available_to_species(m.id, species) or not data.available_to_species(m.building, species):
		return "Not available to this species"
	if not owned.has(m.building):
		return "Requires %s" % _bname(m.building)
	for r in m.requires:
		if data.buildings.has(r) and not owned.has(r):
			return "Requires %s" % _bname(r)
	var done: Array = state.get("research", [])
	for r in m.requires_research:
		if not done.has(r):
			return "Requires research: %s" % r.capitalize()
	if m.requires_hero_level > 0 and int(state.get("hero_level", 0)) < m.requires_hero_level:
		return "Hero level %d" % m.requires_hero_level
	if not m.time_of_day.is_empty() and str(state.get("phase", "day")) != m.time_of_day:
		return "Only at %s" % m.time_of_day
	return ""


# --- Evolution on top (traits, aspects, super form) ---

## Infusions the faction/species can use: [{"mutation", "building", "cost",
## "ticks", "traits": [ids], "aspects": [ids]}] by building id.
func infusions(faction: String, species: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in data.evolution_buildings(faction, species):
		var m: GameData.MutationDef = data.infusion_at(b)
		if m == null:
			continue
		var traits: Array[String] = []
		for t in data.traits_of_building(b):
			traits.append(t.id)
		out.append({"mutation": m.id, "building": b, "cost": m.cost.duplicate(), "ticks": m.ticks,
			"traits": traits, "aspects": data.aspects_of_building(b)})
	return out


## What a chain of mutation ids gives a unit: buildings visited, trait ranks
## and aspects, without a World (tree view: "this node has, by this path").
## Fork picks use the building's first aspect unless `picks` maps building
## -> aspect.
func gains_by_path(path: Array, picks: Dictionary = {}) -> Dictionary:
	var visited: Array[String] = []
	var traits := {}
	var aspects := {}
	for mid: String in path:
		var m: GameData.MutationDef = data.any_mutation(mid)
		if m == null:
			continue
		var revisit := visited.has(m.building)
		var ids: Array[String] = []
		for t in data.traits_of_building(m.building):
			ids.append(t.id)
		for t in m.traits:
			if not ids.has(t):
				ids.append(t)
		for tid in ids:
			var r: int = traits.get(tid, 0)
			if r == 0:
				traits[tid] = 1
			elif revisit and r < (data.traits[tid] as GameData.TraitDef).max_rank:
				traits[tid] = r + 1
		if not revisit:
			visited.append(m.building)
			var offered := data.aspects_of_building(m.building)
			if not offered.is_empty():
				var a: String = picks.get(m.building, offered[0])
				if not offered.has(a):
					a = offered[0]
				aspects[a] = int(aspects.get(a, 0)) + 1
	return {"visited": visited, "traits": traits, "aspects": aspects}


## Set bonuses of a faction/species by threshold.
func set_bonuses(faction: String, species: String = "") -> Array[GameData.SetBonusDef]:
	var out: Array[GameData.SetBonusDef] = []
	for s: GameData.SetBonusDef in data.set_bonuses.values():
		if s.faction == faction and (s.species.is_empty() or s.species.has(species)):
			out.append(s)
	out.sort_custom(func(a: GameData.SetBonusDef, b: GameData.SetBonusDef) -> bool:
		return a.distinct < b.distinct or (a.distinct == b.distinct and a.id < b.id))
	return out


## Two-element hybrids whose aspects the faction/species can reach.
func combos(faction: String, species: String = "") -> Array[GameData.ComboDef]:
	var reach := {}
	for b in data.evolution_buildings(faction, species):
		for a in data.aspects_of_building(b):
			reach[a] = true
	var out: Array[GameData.ComboDef] = []
	var keys := data.combos.keys()
	keys.sort()
	for k: String in keys:
		var c: GameData.ComboDef = data.combos[k]
		if c.aspects.all(func(a: String) -> bool: return reach.has(a)):
			out.append(c)
	return out


# --- Layout (client tree screen and the editor graph share this) ---

## Rows by depth from the roots (a chain goes down), columns ordered by the
## mean column of the parents, then id. The super form gets a row of its
## own at the bottom. Returns:
## {"nodes": {unit_id: {"row", "col"}}, "rows": [[unit ids]], "edges": [edge],
##  "super": {"id", "units", "building", "row", "col"} or {}, "width": n}
func layout(faction: String, species: String = "") -> Dictionary:
	var edges: Array[Dictionary] = []
	for m in mutations(faction, species):
		edges.append(edge(m))
	var lay := rows_for(roots(faction, species), edges)
	var rows: Array = lay["rows"]
	var width: int = lay["width"]
	var nodes: Dictionary = lay["nodes"]
	var sup := {}
	var f := data.super_form_for(faction, species)
	if f != null:
		sup = {"id": f.id, "name": f.name, "units": f.units(), "building": f.building, "row": rows.size(),
			"col": maxi(0, (width - 1) / 2), "cap": f.cap, "cost": f.cost.duplicate(), "ticks": f.ticks}
	return {"nodes": nodes, "rows": rows, "edges": edges, "super": sup, "width": maxi(width, 1)}


## The shared layout rule on plain ids (the editor's graph calls this on its
## unsaved records): rows by longest-path depth from `root_ids`, columns by
## the mean column of the parents, then id. edges: [{"from", "to"}].
## Returns {"nodes": {id: {"row", "col"}}, "rows": [[ids]], "width": n}.
static func rows_for(root_ids: Array, edges: Array) -> Dictionary:
	var depth := {}
	for r: String in root_ids:
		depth[r] = 0
	# Longest-path depth (relaxation, bounded so a cycle cannot loop forever).
	for i in MAX_DEPTH * 2:
		var changed := false
		for e: Dictionary in edges:
			var f: String = e["from"]
			if not depth.has(f):
				continue
			var d: int = depth[f] + 1
			if d > int(depth.get(e["to"], -1)) and d <= MAX_DEPTH * 2:
				depth[e["to"]] = d
				changed = true
		if not changed:
			break
	var rows: Array = []
	var ids := depth.keys()
	ids.sort()
	for id: String in ids:
		var d: int = depth[id]
		while rows.size() <= d:
			rows.append([])
		(rows[d] as Array).append(id)
	var col := {}
	var width := 0
	for r in rows.size():
		var row: Array = rows[r]
		var key := {}
		for id: String in row:
			var sum := 0.0
			var n := 0
			for e: Dictionary in edges:
				if e["to"] == id and col.has(e["from"]):
					sum += col[e["from"]]
					n += 1
			key[id] = sum / n if n > 0 else -1.0
		row.sort_custom(func(a: String, b: String) -> bool:
			return key[a] < key[b] or (key[a] == key[b] and a < b))
		for i in row.size():
			col[row[i]] = i
		width = maxi(width, row.size())
	var nodes := {}
	for r in rows.size():
		for id: String in rows[r]:
			nodes[id] = {"row": r, "col": col[id]}
	return {"nodes": nodes, "rows": rows, "width": maxi(width, 1)}


# --- Checks (the sim-side mirror of tools/validate.py's tree rules) ---

## Problems with the tree of one faction/species: cycles, unreachable
## units, missing buildings, depth over MAX_DEPTH, a super form that cannot
## be reached. Empty = fine.
func problems(faction: String, species: String = "") -> Array[String]:
	var out: Array[String] = []
	var reach := {}
	for r in roots(faction, species):
		reach[r] = true
	var edges := mutations(faction, species)
	for i in edges.size() + 1:
		for m in edges:
			if reach.has(_src(m)):
				reach[m.to_unit] = true
	for m in edges:
		if not data.buildings.has(m.building):
			out.append("%s: unknown building %s" % [m.id, m.building])
		if not reach.has(_src(m)):
			out.append("%s: %s is not reachable from a root" % [m.id, _src(m)])
		if not path_cost(m.to_unit, _src(m), species).is_empty():
			out.append("%s: cycle through %s" % [m.id, m.to_unit])
	var lay := layout(faction, species)
	if (lay["rows"] as Array).size() > MAX_DEPTH + 1:
		out.append("%s/%s: deeper than %d mutations" % [faction, species, MAX_DEPTH])
	var f := data.super_form_for(faction, species)
	if f != null:
		var have := {}
		for b in data.evolution_buildings(faction, species):
			for a in data.aspects_of_building(b):
				have[a] = true
		for a in f.aspects:
			if not have.has(a):
				out.append("%s: aspect %s is offered by no building" % [f.id, a])
		if not data.buildings.has(f.building) or not data.available_to_species(f.building, species):
			out.append("%s: ascension building %s is missing" % [f.id, f.building])
	return out


# --- Internals ---

func _src(m: GameData.MutationDef) -> String:
	return Inputs.primary_source(data, m)


func _faction_of(unit_id: String) -> String:
	var u: GameData.UnitDef = data.units.get(unit_id)
	return u.faction if u != null else ""


func _bname(building_id: String) -> String:
	var b: GameData.BuildingDef = data.buildings.get(building_id)
	return b.name if b != null else building_id


static func _extend(base: Dictionary, e: Dictionary) -> Dictionary:
	var cost: Dictionary = (base["cost"] as Dictionary).duplicate()
	for r: String in e["cost"]:
		cost[r] = int(cost.get(r, 0)) + int(e["cost"][r])
	var path: Array = (base["path"] as Array).duplicate()
	path.append(e["mutation"])
	return {"path": path, "cost": cost, "ticks": int(base["ticks"]) + int(e["ticks"])}


static func _better(a: Dictionary, b: Dictionary) -> bool:
	var ca := 0
	var cb := 0
	for v: int in (a["cost"] as Dictionary).values():
		ca += v
	for v: int in (b["cost"] as Dictionary).values():
		cb += v
	if ca != cb:
		return ca < cb
	return str(a["path"]) < str(b["path"])
