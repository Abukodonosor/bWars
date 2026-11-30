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
extends "evolution_tree/evolution_tree_base.gd"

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
