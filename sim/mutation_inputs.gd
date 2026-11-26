## What a mutation building takes in: MutationDef.inputs as
## [{"match": unit id or tag, "count": n}]. Pure helpers (no World state),
## shared by the sim (mutation_fusion.gd), the client and the tree.
##
## Match words: a unit id; "worker" (tag worker); "fighter" or "warrior"
## (anything that attacks and is not a worker); "ranged" / "melee" (fighters
## by attack kind); any other word is a data tag. Heroes never match.
extends RefCounted

const GameData = preload("game_data.gd")

const WORDS := {"worker": "Worker", "fighter": "Warrior", "warrior": "Warrior", "ranged": "Ranged fighter",
	"melee": "Melee fighter"}


static func matches(data: GameData, unit_id: String, match: String) -> bool:
	var ud: GameData.UnitDef = data.units.get(unit_id)
	if ud == null or ud.has_tag(GameData.TAG_HERO) or ud.has_tag(GameData.TAG_HERO_FORM):
		return false
	if data.units.has(match):
		return unit_id == match
	var worker := ud.has_tag(GameData.TAG_WORKER)
	var fighter := not worker and ud.attack_damage > 0
	match match:
		"worker":
			return worker
		"fighter", "warrior":
			return fighter
		"ranged":
			return fighter and ud.is_ranged()
		"melee":
			return fighter and not ud.is_ranged()
	return ud.has_tag(match)


## True when a unit of this type can fill any input of `m`.
static func accepts(data: GameData, m: GameData.MutationDef, unit_id: String) -> bool:
	for i: Dictionary in m.inputs:
		if matches(data, unit_id, i["match"]):
			return true
	return false


## Fills the inputs from candidate units ([[id, type_id]], in arrival order):
## unit-id inputs first, then tags, each from the earliest candidates.
## {"ok": bool, "used": [ids], "missing": [{"match", "count"}]}.
static func assign(data: GameData, m: GameData.MutationDef, candidates: Array) -> Dictionary:
	var order: Array[Dictionary] = []
	for i: Dictionary in m.inputs:
		if data.units.has(i["match"]):
			order.append(i)
	for i: Dictionary in m.inputs:
		if not data.units.has(i["match"]):
			order.append(i)
	var used: Array[int] = []
	var missing: Array[Dictionary] = []
	for i in order:
		var need: int = i["count"]
		for c: Array in candidates:
			if need == 0:
				break
			if not used.has(int(c[0])) and matches(data, c[1], i["match"]):
				used.append(int(c[0]))
				need -= 1
		if need > 0:
			missing.append({"match": i["match"], "count": need})
	return {"ok": missing.is_empty(), "used": used, "missing": missing}


## "Worker", "Warrior", "Soldier Ant" (+ "s" for several).
static func label(data: GameData, match: String, count := 1) -> String:
	var name: String = data.units[match].name if data.units.has(match) else WORDS.get(match, match.capitalize())
	return name + ("s" if count > 1 else "")


## "Needs: 1 Worker + 1 Warrior" for a mutation entry ("" for a plain one-unit step).
static func needs_text(data: GameData, m: GameData.MutationDef) -> String:
	if not m.is_fusion():
		return ""
	var parts: Array[String] = []
	for i: Dictionary in m.inputs:
		parts.append("%d %s" % [i["count"], label(data, i["match"], i["count"])])
	return "Needs: " + " + ".join(parts)


## "Needs 1 more Warrior" for what assign() left missing ("" when nothing is).
static func missing_text(data: GameData, missing: Array) -> String:
	var parts: Array[String] = []
	for i: Dictionary in missing:
		parts.append("%d more %s" % [i["count"], label(data, i["match"], i["count"])])
	return "" if parts.is_empty() else "Needs " + " and ".join(parts)


## The one unit a tree edge starts from: from_unit, else the first unit-id
## input, else the faction worker for a worker input, else the first
## matching unit type (sorted ids).
static func primary_source(data: GameData, m: GameData.MutationDef) -> String:
	if not m.from_unit.is_empty():
		return m.from_unit
	for i: Dictionary in m.inputs:
		if data.units.has(i["match"]):
			return i["match"]
	var b: GameData.BuildingDef = data.buildings.get(m.building)
	var faction: String = b.faction if b != null else ""
	var f: GameData.FactionDef = data.factions.get(faction)
	for i: Dictionary in m.inputs:
		if i["match"] == "worker" and f != null and not f.worker.is_empty():
			return f.worker
	var ids := data.units.keys()
	ids.sort()
	for id: String in ids:
		if (data.units[id] as GameData.UnitDef).faction == faction and accepts(data, m, id):
			return id
	return ""


## Total supply of the outputs.
static func output_supply(data: GameData, m: GameData.MutationDef) -> int:
	var n := 0
	for o: Dictionary in m.outputs:
		n += (data.units[o["unit"]] as GameData.UnitDef).supply * int(o["count"])
	return n
