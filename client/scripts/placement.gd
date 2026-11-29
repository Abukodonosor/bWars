## Build placement rules on the client side: grid snapping and the ghost's
## validity, which defers to the sim's own placement_error() so the ghost is
## green exactly when the sim would accept the site. Pure for testing.
extends RefCounted

const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

## Snap step in world units (half a metre reads as "on grid" without
## making buildings hard to fit between resources).
const GRID := 0.5


## Snaps x/z to the grid; y keeps the ground height under the cursor.
static func snap(ground: Vector3) -> Vector3:
	return Vector3(snappedf(ground.x, GRID), ground.y, snappedf(ground.z, GRID))


static func to_fixed(p: Vector3) -> Vector2i:
	return Vector2i(Fixed.from_float(p.x), Fixed.from_float(p.z))


## "" when the ghost should be green, else the reason (shown as a tooltip line).
static func check(world: World, player: int, building_type: String, ground: Vector3) -> String:
	var reason := world.placement_error(building_type, to_fixed(snap(ground)), player)
	if not reason.is_empty():
		return reason
	var missing := world.missing_requirements(player, building_type)
	if not missing.is_empty():
		return "requires %s" % world.data.buildings[missing[0]].name
	var cost: Dictionary = world.data.buildings[building_type].cost
	for r: String in cost:
		if world.players[player].get(r, 0) < cost[r]:
			return "not enough %s" % r
	return ""
