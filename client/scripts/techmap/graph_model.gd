## The Race Tech Map as pure data: every node a player of one faction/species
## can get (worker, buildings, mutation steps, units, heroes, upgrades) and
## the edges between them, read from GameData. No scene nodes, no World, so
## the menu (static) and the match (live states, live_state.gd) draw the same
## graph and tools/gen_techmap_doc.py mirrors it for the docs.
##
##   var g := GraphModel.build(data, "ants", "red_ants")
##   g["nodes"]["ant_soldier"] -> {"id", "kind", "band", "name", "tier", ...}
##   g["edges"] -> [{"from", "to", "kind", "label"}]
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const Badge = preload("res://scripts/ui/unit_class_badge.gd")
const Fixed = preload("res://sim/fixed.gd")
const Inputs = preload("res://sim/mutation_inputs.gd")
const EvolutionTree = preload("res://sim/evolution_tree.gd")

## Bands left to right (layout.gd gives each its columns).
const BAND_WORKER := "worker"
const BAND_BUILDING := "building"
const BAND_STEP := "step"
const BAND_UNIT := "unit"
const BAND_HERO := "hero"
const BAND_TITLES := {"worker": "Workers", "building": "Buildings", "step": "Mutation steps",
	"unit": "Soldiers and casters", "hero": "Capital and Heroes"}
## Building lanes, top to bottom inside the building band.
const ROLE_ORDER: Array[String] = ["base", "economy", "supply", "mutation", "upgrade", "defense", "utility"]
## Edge kinds: build (worker -> building), train (building -> unit), at
## (building -> step), input (unit -> step), output (step -> unit), requires
## (dependency, dashed), hire (altar -> hero), research (spire -> upgrade).
const EDGE_KINDS: Array[String] = ["build", "train", "at", "input", "output", "requires", "hire", "research"]
## Shown when data/upgrades is empty: the upgrade tower's planned research.
const PLANNED_UPGRADES: Array[Dictionary] = [
	{"id": "armor", "name": "Carapace Armor", "stat": "armor", "description": "+1 armor for every unit (planned)."},
	{"id": "damage", "name": "Sharpened Mandibles", "stat": "damage", "description": "+10% damage for every unit (planned)."},
	{"id": "speed", "name": "Swift Legs", "stat": "speed", "description": "+10% move speed for every unit (planned)."},
]


## Builds {"faction", "species", "nodes": {id: node}, "edges": [edge]}.
## `upgrades`: dictionaries from data/upgrades ([] = the planned set).
static func build(data: GameData, faction: String, species: String = "", upgrades: Array = []) -> Dictionary:
	var g := {"faction": faction, "species": species, "nodes": {}, "edges": []}
	var f: GameData.FactionDef = data.factions.get(faction)
	if f == null:
		return g
	var tree := EvolutionTree.new(data)
	_add_unit(g, data, f.worker, BAND_WORKER)
	var bids := _buildings(data, faction, species)
	for b: GameData.BuildingDef in bids:
		_add_building(g, data, b, f.worker)
	for m in tree.mutations(faction, species):
		_add_step(g, data, m)
		_add_metamorphosis(g, data, m)
	for b: GameData.BuildingDef in bids:
		for u in b.produces:
			if data.heroes.has(u) or not data.available_to_species(u, species):
				continue
			_add_unit(g, data, u, BAND_UNIT if u != f.worker else BAND_WORKER)
			_edge(g, b.id, u, "train", "Trains · %s" % cost_text(_unit_cost(data, u)))
	_add_heroes(g, data, f, bids)
	_add_upgrades(g, bids, upgrades)
	_fill_unlocks(g)
	return g


static func _buildings(data: GameData, faction: String, species: String) -> Array[GameData.BuildingDef]:
	var out: Array[GameData.BuildingDef] = []
	for b: GameData.BuildingDef in data.buildings.values():
		if b.faction == faction and b.build_ticks > 0 and data.available_to_species(b.id, species):
			out.append(b)
	out.sort_custom(func(a: GameData.BuildingDef, b: GameData.BuildingDef) -> bool:
		return a.id < b.id)
	return out


static func _add_building(g: Dictionary, data: GameData, b: GameData.BuildingDef, worker: String) -> void:
	var role := b.role if not b.has_tag(GameData.TAG_ALTAR) else "capital"
	_node(g, b.id, "building", BAND_BUILDING if role != "capital" else BAND_HERO, b.name, {
		"role": role, "tier": b.tier, "cost": b.cost.duplicate(), "time": seconds(b.build_ticks),
		"description": b.description, "requires": b.requires.duplicate(),
		"stats": "HP %d  Armor %d  Supply %d" % [b.hp, b.armor, b.supply],
		"workers": b.workers_required})
	_edge(g, worker, b.id, "build", "%s · %ds · %d %s" % [cost_text(b.cost), seconds(b.build_ticks),
		b.workers_required, "worker" if b.workers_required == 1 else "workers"])
	for r in b.requires:
		if data.buildings.has(r):
			_edge(g, r, b.id, "requires", "Requires %s" % (data.buildings[r] as GameData.BuildingDef).name)


## A step node per type mutation: building -> step, source(s) -> step -> result.
static func _add_step(g: Dictionary, data: GameData, m: GameData.MutationDef) -> void:
	var src := Inputs.primary_source(data, m)
	var needs := Inputs.needs_text(data, m)
	if needs.is_empty():
		needs = "Needs: 1 %s" % Inputs.label(data, src)
	var to_name: String = (data.units[m.to_unit] as GameData.UnitDef).name if data.units.has(m.to_unit) else m.to_unit
	_node(g, m.id, "step", BAND_STEP, "Into %s" % to_name, {"tier": m.tier, "cost": m.cost.duplicate(),
		"time": seconds(m.ticks), "description": m.description, "needs": needs, "building": m.building,
		"requires": m.requires.duplicate(), "from": src, "result": m.to_unit})
	_add_unit(g, data, src, BAND_UNIT)
	_add_unit(g, data, m.to_unit, BAND_UNIT)
	_edge(g, m.building, m.id, "at", "at %s" % _bname(data, m.building))
	_edge(g, src, m.id, "input", needs)
	for i: Dictionary in m.inputs:
		var other: String = i["match"]
		if data.units.has(other) and other != src:
			_add_unit(g, data, other, BAND_UNIT)
			_edge(g, other, m.id, "input", needs)
	_edge(g, m.id, m.to_unit, "output", "%s · %ds" % [cost_text(m.cost), seconds(m.ticks)])
	for r in m.requires:
		if data.buildings.has(r) and r != m.building:
			_edge(g, r, m.id, "requires", "Requires %s" % _bname(data, r))


## A pupa (sim/metamorphosis.gd) opens on its own: pupa -> step -> adult,
## the step shown at the building that spun the cocoon.
static func _add_metamorphosis(g: Dictionary, data: GameData, m: GameData.MutationDef) -> void:
	var pupa: GameData.UnitDef = data.units.get(m.to_unit)
	if pupa == null or pupa.pupa_into.is_empty() or not data.units.has(pupa.pupa_into):
		return
	var adult: GameData.UnitDef = data.units[pupa.pupa_into]
	var sid := "metamorphosis_%s" % pupa.id
	_node(g, sid, "step", BAND_STEP, "Into %s" % adult.name, {"tier": adult.tier, "cost": {},
		"time": seconds(pupa.pupa_ticks), "description": "The %s opens and the %s emerges." % [pupa.name, adult.name],
		"needs": "Needs: 1 %s (waits, no cost)" % pupa.name, "building": m.building, "requires": [],
		"from": pupa.id, "result": adult.id})
	_add_unit(g, data, adult.id, BAND_UNIT)
	_edge(g, m.building, sid, "at", "at %s" % _bname(data, m.building))
	_edge(g, pupa.id, sid, "input", "Cocoon opens")
	_edge(g, sid, adult.id, "output", "free · %ds" % seconds(pupa.pupa_ticks))


static func _add_unit(g: Dictionary, data: GameData, id: String, band: String) -> void:
	if id.is_empty() or (g["nodes"] as Dictionary).has(id) or not data.units.has(id):
		return
	var u: GameData.UnitDef = data.units[id]
	var kind := "worker" if u.has_tag(GameData.TAG_WORKER) else ("hero" if data.heroes.has(id) else "unit")
	_node(g, id, kind, band, u.name, {"tier": u.tier, "cost": u.cost.duplicate(), "time": seconds(u.build_ticks),
		"description": u.description, "stats": unit_stats(u), "class": Badge.classify(data, id),
		"role": "ranged" if u.attack_kind == GameData.ATTACK_RANGED and u.attack_damage > 0 else
			("melee" if u.attack_damage > 0 else "support")})


static func _add_heroes(g: Dictionary, data: GameData, f: GameData.FactionDef, bids: Array) -> void:
	# FactionDef has no hero list: the altar's produces list is the roster.
	var tiers := ", ".join(f.hero_tiers.map(func(t: int) -> String: return "T%d" % t))
	for b: GameData.BuildingDef in bids:
		if not b.has_tag(GameData.TAG_ALTAR):
			continue
		for h in b.produces:
			if not data.heroes.has(h):
				continue
			_add_unit(g, data, h, BAND_HERO)
			if (g["nodes"] as Dictionary).has(h):
				g["nodes"][h]["slot"] = "Up to %d heroes; slots need buildings of tier %s" % [f.max_heroes, tiers]
				_edge(g, b.id, h, "hire", "Hire · %s" % cost_text(_unit_cost(data, h)))


static func _add_upgrades(g: Dictionary, bids: Array, upgrades: Array) -> void:
	var spire := ""
	for b: GameData.BuildingDef in bids:
		if b.role == "upgrade":
			spire = b.id
	if spire.is_empty():
		return
	var list: Array = upgrades if not upgrades.is_empty() else PLANNED_UPGRADES
	for u: Dictionary in list:
		if u.has("faction") and str(u["faction"]) != g["faction"]:
			continue
		var id := "upgrade_%s_%s" % [g["faction"], u.get("id", "x")]
		# data/upgrades rows are levelled and name their building (the
		# Mutation Tower researches its own tiers); planned rows are flat.
		var at := str(u.get("researched_at", spire))
		if not g["nodes"].has(at):
			at = spire
		var levels: Array = u.get("levels", [])
		var first: Dictionary = levels[0] if not levels.is_empty() and levels[0] is Dictionary else u
		var cost: Dictionary = first.get("cost", {})
		_node(g, id, "upgrade", BAND_STEP, str(u.get("name", id)), {"tier": int(u.get("tier", 2)),
			"cost": cost.duplicate(), "time": int(first.get("time", 0)), "stat": str(u.get("stat", "")),
			"levels": maxi(1, levels.size()), "description": str(u.get("description", "")),
			"planned": upgrades.is_empty(), "building": at})
		_edge(g, at, id, "research", "Research%s" % ("" if cost.is_empty() else " · " + cost_text(cost)))


## Each node lists what it leads to directly (tooltips: "Unlocks ...").
static func _fill_unlocks(g: Dictionary) -> void:
	for e: Dictionary in g["edges"]:
		if e["kind"] == "input":
			continue
		var n: Dictionary = g["nodes"].get(e["from"], {})
		if not n.is_empty() and not (n["unlocks"] as Array).has(e["to"]):
			(n["unlocks"] as Array).append(e["to"])
	for n: Dictionary in g["nodes"].values():
		(n["unlocks"] as Array).sort()


static func _node(g: Dictionary, id: String, kind: String, band: String, name: String, extra: Dictionary) -> void:
	if (g["nodes"] as Dictionary).has(id):
		return
	var n := {"id": id, "kind": kind, "band": band, "name": name, "unlocks": []}
	n.merge(extra)
	g["nodes"][id] = n


static func _edge(g: Dictionary, from: String, to: String, kind: String, label: String) -> void:
	for e: Dictionary in g["edges"]:
		if e["from"] == from and e["to"] == to and e["kind"] == kind:
			return
	(g["edges"] as Array).append({"from": from, "to": to, "kind": kind, "label": label})


# --- Paths and text (shared by the view and the docs) ---

## Node ids on the way from the worker to `id`: its first step chain, the
## buildings hosting each step and their requirements. Deterministic.
static func path_to(g: Dictionary, id: String) -> Array[String]:
	var out: Array[String] = []
	var todo: Array[String] = [id]
	while not todo.is_empty():
		var cur: String = todo.pop_back()
		if out.has(cur):
			continue
		out.append(cur)
		var picked_output := false
		for e: Dictionary in g["edges"]:
			if e["to"] != cur:
				continue
			var k: String = e["kind"]
			# One way into a unit (the first step or trainer), all ways into the rest.
			if k in ["output", "train"] and not picked_output:
				picked_output = true
				todo.append(e["from"])
			elif k in ["at", "input", "requires", "build", "hire", "research"]:
				todo.append(e["from"])
	out.sort()
	return out


static func unit_stats(u: GameData.UnitDef) -> String:
	var spd := float(u.speed) * Fixed.TICK_RATE / Fixed.SCALE
	var s := "HP %d  Armor %d  Speed %.1f  Supply %d" % [u.hp, u.armor, spd, u.supply]
	if u.attack_damage > 0:
		s += "\nDamage %d %s  Range %.1f" % [u.attack_damage, u.damage_type, float(u.attack_range) / Fixed.SCALE]
	return s


static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for r: String in ["food", "minerals"]:
		if int(cost.get(r, 0)) > 0:
			parts.append("%d %s" % [int(cost[r]), r])
	return "free" if parts.is_empty() else " ".join(parts)


static func seconds(ticks: int) -> int:
	return int(round(float(ticks) / Fixed.TICK_RATE))


static func _unit_cost(data: GameData, id: String) -> Dictionary:
	var u: GameData.UnitDef = data.units.get(id)
	return u.cost if u != null else {}


static func _bname(data: GameData, id: String) -> String:
	var b: GameData.BuildingDef = data.buildings.get(id)
	return b.name if b != null else id
