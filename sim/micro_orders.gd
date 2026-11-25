## Micro orders that sit on top of movement and combat: patrol (hold
## position is world._hold). Kept apart from world.gd so the movement and combat owners can
## change those systems without merging through this logic.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")


## Patrol: attack-move along the route in a loop; fights anything met, then
## returns to the waypoint it was walking to.
static func update_patrol(world, u: Entity) -> void:
	if u.patrol.size() < 2:
		world._clear_order(u)
		return
	if world._engage(u):
		return
	var goal: Vector2i = u.patrol[u.patrol_index]
	var before := u.position
	world._step_unit(u, goal, -1)
	# At the waypoint, or as close as terrain allows: turn to the next one.
	if Fixed.dist(u.position, goal) <= u.radius or u.position == before:
		u.patrol_index = (u.patrol_index + 1) % u.patrol.size()


## Starts a patrol from where the unit stands to `to`.
static func start_patrol(u: Entity, to: Vector2i) -> void:
	u.order = Entity.Order.PATROL
	u.patrol = [u.position, to] as Array[Vector2i]
	u.patrol_index = 1
	u.target_pos = to


## Shift-patrol while patrolling extends the loop instead of queueing.
static func extend_patrol(u: Entity, to: Vector2i) -> bool:
	if u.order != Entity.Order.PATROL or not u.queue.is_empty() or u.patrol.size() >= Entity.MAX_QUEUE:
		return false
	u.patrol.append(to)
	return true
