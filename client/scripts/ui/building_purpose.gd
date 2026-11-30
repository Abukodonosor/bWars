## What a building is for, in one plain sentence from data, e.g.
## "Mutates Worker Ant into Soldier Ant; unlocks Spitter Mound, Tunnel
## Entrance and Resin Spire." Shown in the build tooltip and the selection
## panel; tools/building_guide.py writes the same sentence into
## docs/BUILDINGS.md (tests/building_purpose_test.gd keeps them equal).
## The "does" part comes from what the data says it does (heroes, trains,
## mutates, researches, supply, drop-off, income, attack, wall, tunnel);
## the data "purpose" clause replaces it where that says nothing.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")

## Names listed before "and N more".
const LIST := 3


static func sentence(data: GameData, b: GameData.BuildingDef) -> String:
	if b == null:
		return ""
	var does := clauses(data, b)
	var unlocks := _list(_unlocks(data, b))
	var text := ", ".join(does)
	if not unlocks.is_empty():
		text += ("; " if not text.is_empty() else "") + "unlocks " + unlocks
	return (text[0].to_upper() + text.substr(1) + ".") if not text.is_empty() else ""


## The "does" clauses, in a fixed order; [] when data says nothing.
static func clauses(data: GameData, b: GameData.BuildingDef) -> Array[String]:
	var out: Array[String] = []
	if not b.purpose.is_empty():
		out.append(b.purpose)
		return out
	var heroes := b.has_tag("altar") or b.has_tag("tavern")
	var trains: Array[String] = []
	for u: String in b.produces:
		if data.heroes.has(u) or u.begins_with("hero_"):
			heroes = true
		elif data.units.has(u):
			trains.append(data.units[u].name)
	if heroes:
		out.append("summons and revives heroes")
	if not trains.is_empty():
		out.append("trains " + _list(trains))
	# One phrase per input: "Worker Ant into Soldier Ant or Burster".
	var by_input := {}
	var order: Array[String] = []
	for m: GameData.MutationDef in data.mutations_for_building(b.id):
		var pair := _mutation(data, m)
		if not by_input.has(pair[0]):
			by_input[pair[0]] = [] as Array[String]
			order.append(pair[0])
		(by_input[pair[0]] as Array[String]).append(pair[1])
	var muts: Array[String] = []
	for k: String in order:
		muts.append("%s into %s" % [k, " or ".join(by_input[k])])
	if not muts.is_empty():
		out.append("mutates " + _list(muts))
	var lines: Array[String] = []
	var ids: Array = data.upgrades.keys()
	ids.sort()
	for id: String in ids:
		if str(data.upgrades[id].get("researched_at", "")) == b.id:
			lines.append(str(data.upgrades[id].get("name", id)))
	if not lines.is_empty():
		out.append("researches " + _list(lines))
	if b.supply > 0:
		out.append("+%d supply" % b.supply)
	if b.is_dropoff():
		out.append("takes in food and minerals")
	var inc: Array[String] = []
	for r in ["food", "minerals"]:
		if int(b.income.get(r, 0)) > 0:
			inc.append("%d %s" % [int(b.income[r]), r])
	if not inc.is_empty():
		out.append("makes %s per minute" % " and ".join(inc))
	if b.weapon != null:
		out.append("attacks enemies in range")
	if b.has_tag("wall"):
		out.append("blocks enemy paths")
	if b.is_tunnel():
		out.append("moves ground units through linked tunnels")
	return out


## [what goes in, what comes out]: ["Worker Ant", "Soldier Ant"]; a fusion
## ["2 Armoured Tick + Louse", "Behemoth Tick"].
static func _mutation(data: GameData, m: GameData.MutationDef) -> Array[String]:
	var ins: Array[String] = []
	for i: Dictionary in m.inputs:
		var n := int(i.get("count", 1))
		ins.append(("%d " % n if n > 1 else "") + _unit(data, str(i.get("match", ""))))
	if ins.is_empty():
		ins.append(_unit(data, m.from_unit))
	return [" + ".join(ins), _unit(data, m.to_unit) if not m.to_unit.is_empty() else "a stronger form"] as Array[String]


static func _unit(data: GameData, id: String) -> String:
	var u: GameData.UnitDef = data.units.get(id)
	return u.name if u != null else ("any unit" if id == GameData.ANY_UNIT or id.is_empty() else id.replace("_", " "))


## Same-faction buildings that require `b`, by id.
static func _unlocks(data: GameData, b: GameData.BuildingDef) -> Array[String]:
	var ids: Array = data.buildings.keys()
	ids.sort()
	var out: Array[String] = []
	for id: String in ids:
		var o: GameData.BuildingDef = data.buildings[id]
		if o.faction == b.faction and o.requires.has(b.id):
			out.append(o.name)
	return out


## "A", "A and B", "A, B and C", "A, B, C and 2 more".
static func _list(names: Array[String]) -> String:
	if names.is_empty():
		return ""
	if names.size() == 1:
		return names[0]
	if names.size() <= LIST:
		return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]
	return ", ".join(names.slice(0, LIST)) + " and %d more" % (names.size() - LIST)
