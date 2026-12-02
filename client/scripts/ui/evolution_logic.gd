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
extends "res://scripts/ui/evolution_logic/logic_evolve.gd"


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


