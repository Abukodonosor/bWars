## Race building rules on top of the plain footprint test (docs/building_identity.md):
## placement.near (spider web nodes, wasp comb adjacency), placement.dig
## (centipede pits) and upgrades_to (termite mounds regrow in place). Static
## helpers; World.placement_error and construction.gd call them.
extends RefCounted

const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")


## "" or why `def` may not stand at `pos` for `player` (near and dig rules).
## Runs after the footprint checks passed.
static func error(world, player: int, def: GameData.BuildingDef, pos: Vector2i) -> String:
	if def.place_dig and not world.diggable(pos):
		return "needs soft soil to dig into"
	if def.place_near.is_empty():
		return ""
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing \
				and _matches(e.def, def.place_near) and _gap(pos, def.half_extents, e) <= def.place_gap:
			return ""
	return "must be built next to your %s" % _names(world, def.place_near)


## The own finished building of the level before `def` under `pos`, or null.
static func upgrade_base(world, player: int, def: GameData.BuildingDef, pos: Vector2i) -> Entity:
	if def.upgrades_from.is_empty() or player < 0:
		return null
	for e: Entity in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing \
				and e.type_id == def.upgrades_from and absi(pos.x - e.position.x) <= e.half_extents.x \
				and absi(pos.y - e.position.y) <= e.half_extents.y:
			return e
	return null


## Where a BUILD order really goes: the previous level's centre for an
## upgrade (so a whole crew finds the same site), else `pos` unchanged.
static func snap(world, player: int, type_id: String, pos: Vector2i) -> Vector2i:
	var def: GameData.BuildingDef = world.data.buildings.get(type_id)
	var base := upgrade_base(world, player, def, pos) if def != null else null
	return base.position if base != null else pos


## Placement for a next-level building: only on top of its previous level.
static func upgrade_error(world, player: int, def: GameData.BuildingDef, pos: Vector2i) -> String:
	var base := upgrade_base(world, player, def, pos)
	var prev: GameData.BuildingDef = world.data.buildings[def.upgrades_from]
	if base == null:
		return "grow it on a finished %s" % prev.name
	if not base.production.is_empty():
		return "%s is busy training" % prev.name
	return ""


## Turns the previous level under the worker's target into the new level's
## site, in place: same entity, same footprint, HP kept as the floor.
static func start_upgrade(world, u: Entity, def: GameData.BuildingDef) -> Entity:
	var e := upgrade_base(world, u.owner, def, u.target_pos)
	if e == null:
		return null
	e.upgrade_hp = e.hp
	e.type_id = def.id
	e.def = def
	e.constructing = true
	world.construction.init_site(e, def)
	u.target_pos = e.position
	return e


## Cancelling a regrowth reverts to the previous level instead of removing it.
static func revert_upgrade(world, e: Entity) -> void:
	var prev: GameData.BuildingDef = world.data.buildings[e.def.upgrades_from]
	e.type_id = prev.id
	e.def = prev
	e.constructing = false
	e.hp = e.upgrade_hp
	e.upgrade_hp = 0


static func _matches(d: GameData.BuildingDef, near: Array[String]) -> bool:
	if near.has(d.id):
		return true
	for t in d.tags:
		if near.has(t):
			return true
	return false


## Edge-to-edge gap between a footprint at `pos` and building `e` (fixed).
static func _gap(pos: Vector2i, h: Vector2i, e: Entity) -> int:
	var gx := absi(pos.x - e.position.x) - h.x - e.half_extents.x
	var gy := absi(pos.y - e.position.y) - h.y - e.half_extents.y
	return maxi(0, maxi(gx, gy))


static func _names(world, near: Array[String]) -> String:
	var out: Array[String] = []
	for n in near:
		out.append(world.data.buildings[n].name if world.data.buildings.has(n) else n.replace("_", " "))
	return " or ".join(out)
