## Main bases (data "is_main_base": a race's T1 or T2 hall), for the win rule
## (win_conditions.gd), the rebuild gate and the bot.
##
## A main base counts once finished. A base regrowing in place to its next
## level (an upgrade) still counts, since it was finished; a new hall still
## under construction does not. Expansion anchors (feeders) are never main bases.
extends RefCounted

const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")


static func is_main_def(world, type_id: String) -> bool:
	var d: GameData.BuildingDef = world.data.buildings.get(type_id)
	return d != null and d.is_main_base


static func counts(world, e: Entity) -> bool:
	return e.alive and e.kind == Entity.Kind.BUILDING and e.owner >= 0 and is_main_def(world, e.type_id) \
		and (not e.constructing or e.upgrade_hp > 0)


## Player -> number of counting main bases, one pass over the entities.
static func tally(world) -> Dictionary:
	var out := {}
	for e: Entity in world.entities():
		if counts(world, e):
			out[e.owner] = int(out.get(e.owner, 0)) + 1
	return out


static func has_main_base(world, player: int) -> bool:
	for e: Entity in world.entities():
		if e.owner == player and counts(world, e):
			return true
	return false


## True while the player has a main base or a new hall site (built or not):
## a second T1 hall is only offered when this is false.
static func has_base_or_site(world, player: int) -> bool:
	for e: Entity in world.entities():
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING and is_main_def(world, e.type_id):
			return true
	return false


## The race's T1 hall (a main base that is no upgrade) for a building faction.
static func t1_hall(world, faction: String) -> String:
	var ids: Array = world.data.buildings.keys()
	ids.sort()
	for id: String in ids:
		var d: GameData.BuildingDef = world.data.buildings[id]
		if d.is_main_base and d.faction == faction and d.upgrades_from.is_empty():
			return id
	return ""


## Why `player` may not start a new `type_id` (a T1 hall): "" when allowed.
## Rebuilding is always possible without a base; extra halls only with the
## match option allow_extra_main_bases. Upgrades in place are not new halls.
static func build_error(world, player: int, type_id: String) -> String:
	var d: GameData.BuildingDef = world.data.buildings.get(type_id)
	if d == null or not d.is_main_base or not d.upgrades_from.is_empty():
		return ""
	if world.rules.allow_extra_main_bases or not has_base_or_site(world, player):
		return ""
	return "you already have a main base"
