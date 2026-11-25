## What the HUD shows about a resource node: name, remaining / starting
## amount, who is gathering it, and an estimated time to depletion. Pure
## reads of the World (the client never writes sim state), so it is tested
## headless.
##
## The depletion estimate sums each gatherer's yield per round trip:
## gather_amount every (gather_ticks + walk to its drop-off and back). It is
## an estimate (crowding and detours are ignored) and is only shown while
## someone is gathering.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")

## At or below this fraction left a node counts as low (dims / wilts).
const LOW_FRACTION := 0.25

const NAMES := {"minerals": "Mineral Crystal", "food": "Food Source"}
const DEPLETED := {"minerals": "Mineral patch depleted", "food": "Food source depleted"}


static func display_name(kind: String) -> String:
	return NAMES.get(kind, kind.capitalize() + " Node")


static func depleted_message(kind: String) -> String:
	return DEPLETED.get(kind, "%s depleted" % display_name(kind))


## Units (any owner) whose GATHER order targets `node`.
static func gatherers(world: World, node: Entity) -> Array[Entity]:
	var out: Array[Entity] = []
	if node == null:
		return out
	for e in world.entities():
		if e.is_unit() and e.alive and e.order == Entity.Order.GATHER and e.target_id == node.id:
			out.append(e)
	return out


## {"name", "kind", "remaining", "max", "fraction", "low", "gatherers",
##  "own_gatherers", "per_minute", "eta_seconds"}. per_minute is the
## estimated draw on the node; eta_seconds is -1 when nobody gathers.
static func info(world: World, node: Entity, player := -1) -> Dictionary:
	var top := maxi(node.resource_max, node.resource_amount)
	var frac := float(node.resource_amount) / maxi(top, 1)
	var crew := gatherers(world, node)
	var per_tick := 0.0
	var own := 0
	for u in crew:
		if u.owner == player:
			own += 1
		per_tick += _yield_per_tick(world, u, node)
	var per_minute := per_tick * World.TICK_RATE * 60.0
	return {"name": display_name(node.resource_kind), "kind": node.resource_kind,
		"remaining": node.resource_amount, "max": top, "fraction": frac, "low": frac <= LOW_FRACTION,
		"gatherers": crew.size(), "own_gatherers": own, "per_minute": per_minute,
		"eta_seconds": node.resource_amount / (per_tick * World.TICK_RATE) if per_tick > 0.0 else -1.0}


## "1:05" / "12s" style.
static func format_eta(seconds: float) -> String:
	if seconds < 0.0:
		return ""
	var s := ceili(seconds)
	return "%d:%02d" % [s / 60, s % 60] if s >= 60 else "%ds" % s


static func _yield_per_tick(world: World, u: Entity, node: Entity) -> float:
	var def: GameData.UnitDef = world.data.units[u.type_id]
	if def.gather_amount <= 0 or u.speed <= 0:
		return 0.0
	var drop := world._nearest_dropoff(u)
	var walk := 0.0
	if drop != null:
		# Units stop when touching, so the walk is the gap between the edges.
		var gap := Fixed.dist(node.position, drop.position) - node.radius - drop.radius - 2 * u.radius
		walk = 2.0 * maxf(0.0, float(gap)) / u.speed
	return float(def.gather_amount) / (def.gather_ticks + walk + 2.0)
