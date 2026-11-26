## Player-facing text about buildings and units from data: the extra lines
## of the hover tooltip (role, description, construction, what it makes) and
## the "X complete" message naming what the player can do now.
## Pure functions over the World.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const UnitInfo = preload("unit_info.gd")

const WRAP := 64


## Lines added under the hover tooltip's title and HP line.
static func hover_lines(world: World, e: Entity, own: bool) -> PackedStringArray:
	var out := PackedStringArray()
	if e == null or e.kind == Entity.Kind.RESOURCE:
		return out
	var def: Object = world.data.units.get(e.type_id) if e.is_unit() else world.data.buildings.get(e.type_id)
	if def == null:
		return out
	var role := str(def.get("role")) if def.get("role") != null else ""
	if not role.is_empty():
		out.append("Role: " + role.capitalize())
	for t in [UnitInfo.description(def), UnitInfo.tooltip_line(def)]:
		out.append_array(wrap_text(t))
	if e.kind != Entity.Kind.BUILDING:
		return out
	var b: GameData.BuildingDef = def
	if e.constructing:
		var crew: Dictionary = preload("health_bars.gd").crew_text(world, e)
		out.append("Under construction %d%%  ·  workers %d / %d needed" % [
			100 * e.build_progress / maxi(e.build_total, 1), crew["assigned"], crew["required"]])
	elif own:
		out.append_array(wrap_text(options_text(world, b)))
	return out


## "Trains Worker, Soldier · Mutates Worker → Soldier · Unlocks Spire".
static func options_text(world: World, b: GameData.BuildingDef) -> String:
	var parts: Array[String] = []
	var trains: Array[String] = []
	for u in b.produces:
		if world.data.units.has(u):
			trains.append(world.data.units[u].name)
	if not trains.is_empty():
		parts.append("Trains " + ", ".join(trains))
	var muts: Array[String] = []
	for m: GameData.MutationDef in world.data.mutations_for_building(b.id):
		if world.data.units.has(m.from_unit) and world.data.units.has(m.to_unit):
			muts.append("%s → %s" % [world.data.units[m.from_unit].name, world.data.units[m.to_unit].name])
	if not muts.is_empty():
		parts.append("Mutates " + ", ".join(muts))
	var unlocks := unlocked_by(world, b.id)
	if not unlocks.is_empty():
		parts.append("Unlocks " + ", ".join(unlocks))
	return "  ·  ".join(parts)


## Buildings that list `building_id` among their requirements.
static func unlocked_by(world: World, building_id: String) -> Array[String]:
	var out: Array[String] = []
	for other: GameData.BuildingDef in world.data.buildings.values():
		if other.requires.has(building_id):
			out.append(other.name)
	return out


## Completion notice: "Chitin Forge complete: Mutates Worker → Soldier".
static func completion_text(world: World, building_id: String) -> String:
	var b: GameData.BuildingDef = world.data.buildings[building_id]
	var opts := options_text(world, b)
	return "%s complete%s" % [b.name, (": " + opts) if not opts.is_empty() else ""]


## Caption under the placement ghost: workers, time and what it unlocks.
static func placement_note(world: World, building_id: String) -> String:
	var b: GameData.BuildingDef = world.data.buildings[building_id]
	var parts: Array[String] = ["%d worker%s" % [b.workers_required, "" if b.workers_required == 1 else "s"],
		"%ds" % roundi(UnitInfo.secs(b.build_ticks))]
	var opts := options_text(world, b)
	if not opts.is_empty():
		parts.append(opts)
	return "  ·  ".join(parts)


static func wrap_text(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		if line.length() + word.length() + 1 > WRAP and not line.is_empty():
			out.append(line)
			line = word
		else:
			line = word if line.is_empty() else line + " " + word
	if not line.is_empty():
		out.append(line)
	return out
