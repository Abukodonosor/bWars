## Evolution for the UI, as pure functions over a read-only World (headless
## testable, no nodes). The command card's Evolve page, right-click on a
## mutation building, the centre panel's evolution row and the Evolution Tree
## screen all read from here; the sim validates every command again.
##
##   options(world, player, ids, species)      -> Evolve page entries, per unit type
##   commands(world, player, ids, mut, b, ...) -> Commands for a picked step (mixed selection: per type)
##   smart_commands(world, player, ids, b, ..) -> right-click a mutation building
##   evolution_row(world, unit_id)              -> centre panel row (traits, element, progress, next steps)
##   ready_ids(world, player, ids)              -> units that could evolve now (glow)
##   tree_model(world, player, species, sel)    -> nodes/edges/states for the tree screen
##   element_ring(data)                         -> the four elements and the matrix
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EvolutionTree = preload("res://sim/evolution_tree.gd")
const FusionLogic = preload("fusion_logic.gd")
const Inputs = preload("res://sim/mutation_inputs.gd")

## Chip colour for units and buildings without an element.
const NEUTRAL_COLOR := Color("8a8f98")
const LOCKED_COLOR := Color("5a5f66")
const READY_COLOR := Color("ffcf5a")
const ROMAN: Array[String] = ["", "I", "II", "III", "IV", "V"]


# --- Command card: Evolve page ---

## One entry per (unit type in the selection, step): type mutations from data
## (even when their building is missing: locked with the reason), then the
## infusions and ascensions of the player's own mutation buildings. Each:
## {"id", "kind", "mutation", "from_type", "count", "title", "short", "to_type",
##  "building", "building_name", "cost", "ticks", "why", "ready", "rows",
##  "aspects", "traits", "rank"}. why = "" when it can start now.
static func options(world: World, player: int, ids: Array[int], species := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rep in _representatives(world, player, ids):
		var u: Entity = rep["unit"]
		var seen := {}
		var keys := world.data.mutations.keys()
		keys.sort()
		for mid: String in keys:
			var m: GameData.MutationDef = world.data.mutations[mid]
			if m.from_unit != u.type_id or not world.data.available_to_species(mid, species):
				continue
			seen[mid] = true
			out.append(_option(world, player, u, rep["count"], m, _own_building(world, player, m.building, u.position)))
		var btypes := {}
		for b: Entity in world.entities():
			if b.kind == Entity.Kind.BUILDING and b.owner == player and not b.constructing:
				btypes[b.type_id] = b
		var bkeys := btypes.keys()
		bkeys.sort()
		for bt: String in bkeys:
			for m in world.mutation_rules.steps_at(u, btypes[bt]):
				if seen.has(m.id):
					continue
				seen[m.id] = true
				out.append(_option(world, player, u, rep["count"], m, _own_building(world, player, bt, u.position)))
	return out


static func _option(world: World, player: int, u: Entity, count: int, m: GameData.MutationDef, b: Entity) -> Dictionary:
	var rules = world.mutation_rules
	var to_type: String = rules.result_type(u, m)
	var why := ""
	if b == null:
		why = "Requires a finished %s" % _bname(world, m.building)
	else:
		why = rules.order_error(u, b, m)
	var cost: Dictionary = rules.cost_for(u, m)
	if why.is_empty():
		why = _shortfall(world, player, cost)
	if why.is_empty():
		var extra: int = world.data.units[to_type].supply - world.data.units[u.type_id].supply
		if not world.has_supply_for(player, extra):
			why = "Supply is full: build more houses"
	var gain: Dictionary = world.evolution.gain_preview(u, m.building, m.traits)
	var traits: Array[String] = []
	traits.assign(gain["gained"])
	traits.append_array(gain["ranked"])
	return {"id": m.id, "kind": m.kind, "mutation": m, "from_type": u.type_id, "count": count,
		"title": step_title(world, u, m), "short": step_short(world, u, m), "to_type": to_type,
		"building": m.building, "building_name": _bname(world, m.building), "building_id": b.id if b != null else -1,
		"cost": cost, "ticks": m.ticks, "why": _capital(why), "ready": why.is_empty(),
		"rows": world.evolution.experience_progress(u, m), "aspects": world.data.aspects_of_building(m.building),
		"traits": traits, "rank": m.rank, "needs": Inputs.needs_text(world.data, m)}


## "Evolve into Major Ant", "Infuse at the Chitin Forge", "Ascend: Super Beetle".
static func step_title(world: World, u: Entity, m: GameData.MutationDef) -> String:
	match m.kind:
		GameData.MUTATION_INFUSE:
			return "Infuse at the %s" % _bname(world, m.building)
		GameData.MUTATION_ASCEND:
			return "Ascend: %s" % world.data.units[world.mutation_rules.result_type(u, m)].name
	var to_name: String = world.data.units[m.to_unit].name
	return "Evolve into %s%s" % [to_name, (" (rank %s)" % ROMAN[clampi(m.rank, 0, 5)]) if m.rank > 0 else ""]


## Short card label: the target's name, or the building for an infusion.
static func step_short(world: World, u: Entity, m: GameData.MutationDef) -> String:
	if m.kind == GameData.MUTATION_INFUSE:
		return _bname(world, m.building)
	return world.data.units[world.mutation_rules.result_type(u, m)].name


## Commands for a picked step: every selected unit that can take it (type
## mutations: units of its from_unit; infusions/ascensions: any eligible
## fighter) walks into `building` (or the nearest one), as one group.
static func commands(world: World, player: int, ids: Array[int], mutation_id: String, building: Entity,
		shift := false, aspect := "") -> Array[Command]:
	var m: GameData.MutationDef = world.data.any_mutation(mutation_id)
	if m == null:
		return []
	var units: Array[int] = []
	for id in _own(world, player, ids):
		var u := world.get_entity(id)
		var b := building if building != null else _own_building(world, player, m.building, u.position)
		if b != null and b.type_id == m.building and world.mutation_rules.resolve(u, b, m.id) != null:
			units.append(id)
	if units.is_empty():
		return []
	var target := building if building != null else _own_building(world, player, m.building, world.get_entity(units[0]).position)
	if target == null:
		return []
	return [Command.mutate(world.tick, player, units, target.id, m.id, shift, aspect)]


## Right-click on an own mutation building: every selected unit with a step
## there (its type mutation, else the ascension or the infusion) goes in; a
## mixed selection evolves per type (the sim picks each unit's step).
## Returns [] when nobody has a step there (the caller moves them instead).
static func smart_commands(world: World, player: int, ids: Array[int], building: Entity, shift := false) -> Array[Command]:
	if building == null or building.kind != Entity.Kind.BUILDING or building.owner != player or building.constructing:
		return []
	# Fusions first: whole input sets from the selection go in together.
	var fused := FusionLogic.smart(world, player, ids, building, shift)
	var out: Array[Command] = []
	out.assign(fused["commands"])
	var units: Array[int] = []
	for id in _own(world, player, ids):
		if not (fused["used"] as Array).has(id) and world.mutation_rules.default_for(world.get_entity(id), building) != null:
			units.append(id)
	if not units.is_empty():
		out.append(Command.mutate(world.tick, player, units, building.id, "", shift))
	return out


## Units for which `building` offers a step (right-click split in Orders.smart).
static func evolvers_at(world: World, player: int, ids: Array[int], building: Entity) -> Array[int]:
	var out: Array[int] = []
	if building == null or building.kind != Entity.Kind.BUILDING or building.owner != player or building.constructing:
		return out
	for id in _own(world, player, ids):
		if world.mutation_rules.default_for(world.get_entity(id), building) != null:
			out.append(id)
	return out


## Own finished buildings offering `mutation_id` to at least one of `ids`
## (MUTATE_PICK highlights these).
static func pick_targets(world: World, player: int, ids: Array[int], mutation_id: String) -> Array[int]:
	var out: Array[int] = []
	var m: GameData.MutationDef = world.data.any_mutation(mutation_id)
	if m == null:
		return out
	for b: Entity in world.entities():
		if b.kind == Entity.Kind.BUILDING and b.owner == player and b.type_id == m.building and not b.constructing:
			out.append(b.id)
	return out


# --- Centre panel ---

## Everything the centre panel's evolution row shows for one unit:
## {"name", "element", "element_name", "color", "combo", "traits": [{"id",
##  "name", "icon", "rank", "rank_text"}], "aspects": {id: points},
##  "visited": n, "total": n, "missing": [building names], "form",
##  "next": [{"id", "title", "rows", "ready", "why"}], "ready": bool,
##  "mutating": 0..1 or -1, "progress_text": "Super bug progress: 3/5 buildings"}
static func evolution_row(world: World, unit_id: int) -> Dictionary:
	var u := world.get_entity(unit_id)
	if u == null or not u.is_unit():
		return {}
	var evo = world.evolution
	var element: String = evo.element_of(u)
	var combo: GameData.ComboDef = evo.combo_of(u)
	var traits: Array[Dictionary] = []
	if u.evolution != null:
		for tid in u.evolution.trait_ids():
			var t: GameData.TraitDef = world.data.traits.get(tid)
			if t == null:
				continue
			var r: int = u.evolution.traits[tid]
			traits.append({"id": tid, "name": t.name, "icon": t.icon, "rank": r,
				"rank_text": ROMAN[clampi(r, 0, 5)] if t.max_rank > 1 else "", "description": t.description})
	var prog: Dictionary = evo.progress(u)
	var form := ""
	var b = evo.bonus_of(u)
	if b != null:
		for s in b.sets:
			if not s.form.is_empty():
				form = s.form
	var next: Array[Dictionary] = []
	var ready := false
	if u.owner >= 0:
		for opt in options(world, u.owner, [u.id] as Array[int], world.species_of(u.owner)):
			next.append({"id": opt["id"], "title": opt["title"], "rows": opt["rows"], "ready": opt["ready"], "why": opt["why"]})
			ready = ready or opt["ready"]
	var missing: Array[String] = []
	for bid: String in prog["missing"]:
		missing.append(_bname(world, bid))
	return {"name": evo.display_name(u), "element": element,
		"element_name": world.data.aspects[element].name if not element.is_empty() else "",
		"color": element_color(world.data, element, combo), "combo": combo.name if combo != null else "",
		"traits": traits, "aspects": u.evolution.aspects.duplicate() if u.evolution != null else {},
		"visited": (prog["visited"] as Array).size(), "total": prog["total"], "missing": missing, "form": form,
		"next": next, "ready": ready, "mutating": world.mutation_progress(u.id),
		"progress_text": "Super bug progress: %d/%d buildings" % [(prog["visited"] as Array).size(), prog["total"]]}


## One line for the centre panel: "Fire · Chitin Plating II, Venom Glands ·
## Super bug progress: 2/5 buildings · Next: Major Ant (Hits 6/10)" or
## "... · Ready to evolve". Enemies show only their element (scouting).
## with_ready = false leaves "Ready to evolve" out (the panel shows a badge).
static func row_text(world: World, u: Entity, player: int, with_ready := true) -> String:
	if u == null or not u.is_unit():
		return ""
	if u.owner != player:
		var s := scout_aspect(world, u.id)
		return "" if s.is_empty() else "Element: %s" % s["name"]
	var row := evolution_row(world, u.id)
	var parts: Array[String] = []
	if not String(row["combo"]).is_empty():
		parts.append(row["combo"])
	elif not String(row["element_name"]).is_empty():
		parts.append(row["element_name"])
	var traits: Array[String] = []
	for t: Dictionary in row["traits"]:
		traits.append(("%s %s" % [t["name"], t["rank_text"]]).strip_edges())
	if not traits.is_empty():
		parts.append(", ".join(traits))
	if row["total"] > 0 and row["visited"] > 0:
		parts.append(row["progress_text"])
	if row["mutating"] >= 0.0:
		parts.append("Evolving %d%%" % roundi(row["mutating"] * 100.0))
	elif row["ready"]:
		if with_ready:
			parts.append("Ready to evolve")
	else:
		for n: Dictionary in row["next"]:
			var bars: Array[String] = []
			for r: Dictionary in n["rows"]:
				bars.append("%s %d/%d" % [r["label"], r["have"], r["need"]])
			if not bars.is_empty():
				parts.append("Next: %s (%s)" % [n["title"], ", ".join(bars)])
				break
	return "  ·  ".join(parts)


static func row_color(world: World, u: Entity) -> Color:
	if u == null or u.evolution == null:
		return Color.WHITE
	return element_color(world.data, world.evolution.element_of(u), world.evolution.combo_of(u)).lightened(0.35)


## Selected own units that could evolve right now ("Ready to evolve" glow).
static func ready_ids(world: World, player: int, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in _own(world, player, ids):
		if not world.evolution.ready_steps(world.get_entity(id)).is_empty():
			out.append(id)
	return out


## Aspect (or hybrid) chip colour.
static func element_color(data: GameData, element: String, combo: GameData.ComboDef = null) -> Color:
	if combo != null:
		return Color(combo.color)
	if element.is_empty() or not data.aspects.has(element):
		return NEUTRAL_COLOR
	return Color((data.aspects[element] as GameData.AspectDef).color)


## Enemy aspect for the scouting icon above units and in the hover card:
## {"element", "name", "color", "icon", "combo"} or {} (no element).
static func scout_aspect(world: World, unit_id: int) -> Dictionary:
	var u := world.get_entity(unit_id)
	if u == null or not u.is_unit() or u.evolution == null:
		return {}
	var element: String = world.evolution.element_of(u)
	if element.is_empty():
		return {}
	var a: GameData.AspectDef = world.data.aspects[element]
	var combo: GameData.ComboDef = world.evolution.combo_of(u)
	return {"element": element, "name": combo.name if combo != null else a.name, "icon": combo.icon if combo != null else a.icon,
		"color": element_color(world.data, element, combo), "combo": combo.id if combo != null else ""}


# --- Evolution Tree screen ---

## The faction tree with live states for the player:
## {"rows": [[unit ids]], "nodes": {unit_id: {"row", "col", "name", "owned",
##  "in_production", "state": "owned"|"available"|"locked", "why", "color",
##  "on_path": bool, "selected": bool}}, "edges": [{"mutation", "from", "to",
##  "label", "cost", "building", "why", "on_path"}], "infusions": [...],
##  "super": {...}, "sets": [...], "combos": [...], "ring": element_ring(),
##  "progress_text"}
static func tree_model(world: World, player: int, species: String, selected_ids: Array[int], focus_unit := "") -> Dictionary:
	var faction := _faction_of_player(world, player)
	var tree := EvolutionTree.new(world.data)
	var lay := tree.layout(faction, species)
	var state: Dictionary = world.mutation_rules.state_for(player)
	var counts := {}
	var making := {}
	var sel_type := ""
	for e: Entity in world.entities():
		if e.owner != player:
			continue
		if e.is_unit():
			counts[e.type_id] = int(counts.get(e.type_id, 0)) + 1
			if e.mutating or e.order == Entity.Order.MUTATE:
				making[e.mutation_to] = int(making.get(e.mutation_to, 0)) + 1
			if selected_ids.has(e.id) and sel_type.is_empty():
				sel_type = e.type_id
		elif e.kind == Entity.Kind.BUILDING:
			for p in e.production:
				making[p] = int(making.get(p, 0)) + 1
	var path: Array = []
	if not sel_type.is_empty() and not focus_unit.is_empty():
		path = tree.path_cost(sel_type, focus_unit, species).get("path", [])
	var edges: Array[Dictionary] = []
	var reachable := {}
	for r in tree.roots(faction, species):
		reachable[r] = true
	for e: Dictionary in lay["edges"]:
		var why: String = tree.locked_reason(e["mutation"], state)
		if why.is_empty():
			reachable[e["to"]] = true
		# A fusion also draws from its other unit inputs (dashed in the view).
		var extra: Array[String] = []
		for i: Dictionary in e["inputs"]:
			if world.data.units.has(i["match"]) and i["match"] != e["from"] and lay["nodes"].has(i["match"]):
				extra.append(i["match"])
		edges.append({"mutation": e["mutation"], "from": e["from"], "to": e["to"], "building": e["building"],
			"label": ("%s  %s  %s" % [_bname(world, e["building"]), _cost_text(e["cost"]), e["needs"]]).strip_edges(),
			"cost": e["cost"], "why": why, "on_path": path.has(e["mutation"]), "extra_from": extra,
			"needs": e["needs"]})
	var nodes := {}
	for id: String in lay["nodes"]:
		var ud: GameData.UnitDef = world.data.units[id]
		var owned: int = counts.get(id, 0)
		var st := "owned" if owned > 0 else ("available" if reachable.has(id) else "locked")
		var why := ""
		if st == "locked":
			for e in edges:
				if e["to"] == id:
					why = e["why"]
					break
		nodes[id] = {"row": lay["nodes"][id]["row"], "col": lay["nodes"][id]["col"], "name": ud.name, "owned": owned,
			"in_production": making.get(id, 0), "state": st, "why": why, "color": NEUTRAL_COLOR,
			"on_path": id == sel_type or id == focus_unit or path.any(func(mid: String) -> bool:
				return (world.data.mutations[mid] as GameData.MutationDef).to_unit == id),
			"selected": id == sel_type, "stats": _stats_text(ud)}
	var infusions: Array[Dictionary] = []
	for inf in tree.infusions(faction, species):
		var names: Array[String] = []
		for t: String in inf["traits"]:
			names.append(world.data.traits[t].name)
		var asp: Array[Dictionary] = []
		for a: String in inf["aspects"]:
			var ad: GameData.AspectDef = world.data.aspects[a]
			asp.append({"id": a, "name": ad.name, "color": Color(ad.color), "icon": ad.icon})
		infusions.append({"building": inf["building"], "name": _bname(world, inf["building"]), "traits": names,
			"aspects": asp, "fork": asp.size() > 1, "cost": inf["cost"],
			"owned": (state["buildings"] as Array).has(inf["building"])})
	var sup: Dictionary = (lay["super"] as Dictionary).duplicate()
	if not sup.is_empty():
		var f: GameData.SuperFormDef = world.data.super_forms[sup["id"]]
		sup["unit_name"] = world.data.units[f.unit].name
		sup["requires"] = f.aspects.map(func(a: String) -> String: return world.data.aspects[a].name)
		sup["owned"] = world.evolution.super_count(player, f)
	var sets: Array[Dictionary] = []
	for s in tree.set_bonuses(faction, species):
		sets.append({"name": s.name, "distinct": s.distinct, "description": s.description})
	var combos: Array[Dictionary] = []
	for c in tree.combos(faction, species):
		combos.append({"name": c.name, "aspects": c.aspects, "color": Color(c.color), "description": c.description})
	var progress_text := ""
	var sel := world.get_entity(selected_ids[0]) if not selected_ids.is_empty() else null
	if sel != null and sel.is_unit() and sel.owner == player:
		var p: Dictionary = world.evolution.progress(sel)
		progress_text = "Super bug progress: %d/%d buildings" % [(p["visited"] as Array).size(), p["total"]]
	return {"faction": faction, "species": species, "rows": lay["rows"], "width": lay["width"], "nodes": nodes,
		"edges": edges, "infusions": infusions, "super": sup, "sets": sets, "combos": combos,
		"ring": element_ring(world.data), "progress_text": progress_text}


## The element ring for the diagram and the help panel:
## {"elements": [{"id", "name", "color", "icon", "description", "beats"}],
##  "matrix": {att: {tgt: pct}}, "hooks": [{"id", "attacker", "target", "text"}]}
static func element_ring(data: GameData) -> Dictionary:
	var els: Array[Dictionary] = []
	for e in GameData.ELEMENTS:
		var a: GameData.AspectDef = data.aspects.get(e)
		if a == null:
			continue
		var beats := ""
		for t in GameData.ELEMENTS:
			if t != e and data.element_percent(e, t) > 100 and (beats.is_empty() or data.element_percent(e, t) > data.element_percent(e, beats)):
				beats = t
		els.append({"id": e, "name": a.name, "color": Color(a.color), "icon": a.icon, "description": a.description, "beats": beats})
	var hooks: Array[Dictionary] = []
	for h in data.element_hooks:
		hooks.append({"id": h.id, "attacker": h.attacker, "target": h.target, "vfx": h.vfx})
	return {"elements": els, "matrix": data.element_matrix.duplicate(true), "hooks": hooks}


## "Water hits Fire for 130%" lines for tooltips and the help panel.
static func matchup_lines(data: GameData, element: String) -> Array[String]:
	var out: Array[String] = []
	for t in GameData.ELEMENTS:
		var pct := data.element_percent(element, t)
		if pct != 100 and data.aspects.has(t):
			out.append("vs %s: %d%% damage" % [data.aspects[t].name, pct])
	return out


# --- Helpers ---

static func _representatives(world: World, player: int, ids: Array[int]) -> Array[Dictionary]:
	var by_type := {}
	var order: Array[String] = []
	for id in _own(world, player, ids):
		var u := world.get_entity(id)
		if not by_type.has(u.type_id):
			by_type[u.type_id] = {"unit": u, "count": 0}
			order.append(u.type_id)
		by_type[u.type_id]["count"] += 1
	var out: Array[Dictionary] = []
	for t in order:
		out.append(by_type[t])
	return out


static func _own(world: World, player: int, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		var e := world.get_entity(id)
		if e != null and e.is_unit() and e.owner == player and not e.mutating and not e.in_tunnel and not e.burrowed:
			out.append(id)
	return out


static func _own_building(world: World, player: int, type_id: String, near: Vector2i) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e: Entity in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == player and e.type_id == type_id and not e.constructing:
			var d := Fixed.dist(near, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


static func _faction_of_player(world: World, player: int) -> String:
	for e: Entity in world.entities():
		if e.owner == player and e.is_unit():
			return (world.data.units[e.type_id] as GameData.UnitDef).faction
		if e.owner == player and e.kind == Entity.Kind.BUILDING:
			return (world.data.buildings[e.type_id] as GameData.BuildingDef).faction
	return ""


static func _bname(world: World, building_id: String) -> String:
	var b: GameData.BuildingDef = world.data.buildings.get(building_id)
	return b.name if b != null else building_id


static func _shortfall(world: World, player: int, cost: Dictionary) -> String:
	var short: Array[String] = []
	var keys := cost.keys()
	keys.sort()
	for r: String in keys:
		if world.players[player].get(r, 0) < cost[r]:
			short.append(r)
	return "Not enough %s" % " and ".join(short) if not short.is_empty() else ""


static func _cost_text(cost: Dictionary) -> String:
	return "%d/%d" % [int(cost.get("food", 0)), int(cost.get("minerals", 0))]


static func _stats_text(ud: GameData.UnitDef) -> String:
	return "HP %d  Armor %d  Damage %d  Supply %d" % [ud.hp, ud.armor, ud.attack_damage, ud.supply]


static func _capital(s: String) -> String:
	return s if s.is_empty() else s[0].to_upper() + s.substr(1)
