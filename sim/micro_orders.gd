## Micro orders that sit on top of movement and combat: hold position and
## patrol. Kept apart from world.gd so the movement and combat owners can
## change those systems without merging through this logic.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")


## Hold position: never moves. Keeps hitting its target while that stays in
## attack range, else picks the nearest enemy already in range (lowest id on
## ties). Lets a choke hold without units chasing out of formation.
static func update_hold(world, u: Entity) -> void:
	var ud: GameData.UnitDef = world.data.units[u.type_id]
	if ud.attack_damage <= 0 or u.hidden or u.burrowed:
		return
	var t: Entity = world.get_entity(u.attack_target)
	if t == null or not world.can_attack(u, t) or not _in_range(u, ud, t):
		t = null
		var best_d := 0
		for e: Entity in world.entities():
			if not world.can_attack(u, e) or not _in_range(u, ud, e):
				continue
			var d := Fixed.dist(u.position, e.position) - e.radius
			if t == null or d < best_d:
				t = e
				best_d = d
		u.attack_target = t.id if t != null else -1
	if t != null:
		world._fight(u, t)


static func _in_range(u: Entity, ud: GameData.UnitDef, t: Entity) -> bool:
	return Fixed.dist(u.position, t.position) <= ud.attack_range + u.radius + t.radius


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
