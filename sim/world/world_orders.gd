## World orders: rally routes, queued and started orders, build and gather
## checks, training, and clearing an order.
extends RefCounted

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const MicroOrders = preload("res://sim/micro_orders.gd")
const MainBase = preload("res://sim/main_base.gd")

var wo: World


func _init(world: World) -> void:
	wo = world


func _apply_rally(cmd: Command) -> void:
	for id in cmd.unit_ids:
		var b := wo.get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != cmd.player:
			wo._reject(cmd, "rally needs your own building")
			continue
		if cmd.type == Command.Type.CLEAR_RALLY or not cmd.queued:
			b.rally_queue.clear()
		if cmd.type == Command.Type.CLEAR_RALLY:
			continue
		for p: Dictionary in cmd.rally:
			if b.rally_queue.size() >= Entity.MAX_QUEUE:
				wo._reject(cmd, "rally route full")
				break
			var kind := str(p.get("kind", "move"))
			if not World.RALLY_KINDS.has(kind):
				wo._reject(cmd, "unknown rally kind %s" % kind)
				continue
			var q := Entity.QueuedOrder.new()
			q.order = World.RALLY_KINDS[kind]
			# Rally points arrive in an untyped Dictionary from the client or
			# the network: a non-Vector2i would raise mid-tick, and an
			# off-map point would send every new unit off the map.
			var pos: Variant = p.get("pos", b.position)
			if typeof(pos) != TYPE_VECTOR2I:
				wo._reject(cmd, "bad rally point")
				continue
			q.target_pos = wo.clamp_to_map(pos)
			q.target_id = int(p.get("target_id", -1)) if kind == "gather" or kind == "follow" else -1
			b.rally_queue.append(q)


## A unit that just came out of `b` (trained or mutated) takes the rally
## route as its orders: the first now, the rest queued. Follow points aim at
## the followed unit's current spot; gather points become moves for units
## that cannot gather there.
func _send_along_rally(u: Entity, b: Entity) -> void:
	if b == null or b.rally_queue.is_empty():
		return
	var started := false
	for rq in b.rally_queue:
		var q := Entity.QueuedOrder.new()
		q.order = rq.order
		q.target_pos = rq.target_pos
		q.target_id = rq.target_id
		if q.order == Entity.Order.MOVE and q.target_id >= 0:
			var t := wo.get_entity(q.target_id)
			if t != null:
				q.target_pos = t.position
			q.target_id = -1
		elif q.order == Entity.Order.GATHER and not _gather_error(u, wo.get_entity(q.target_id)).is_empty():
			q.order = Entity.Order.MOVE
			q.target_id = -1
		if not started:
			started = _start_order(u, q)
		elif u.queue.size() < Entity.MAX_QUEUE:
			u.queue.append(q)


func _start_next_queued(u: Entity) -> void:
	while not u.queue.is_empty():
		var q: Entity.QueuedOrder = u.queue.pop_front()
		if _start_order(u, q):
			return


## Starts an order now. Returns false (unit stays idle) when a queued order's
## target has gone away since it was queued.
func _start_order(u: Entity, q: Entity.QueuedOrder) -> bool:
	_clear_order(u)
	match q.order:
		Entity.Order.HOLD:
			u.order = Entity.Order.HOLD
		Entity.Order.MOVE, Entity.Order.ATTACK_MOVE:
			u.order = q.order
			u.target_pos = q.target_pos
			u.speed_cap = q.speed_cap
			u.move_group = q.group
			u.group_size = q.group_size
			u.arrived_group = -1
		Entity.Order.PATROL:
			MicroOrders.start_patrol(u, q.target_pos)
		Entity.Order.SURROUND, Entity.Order.HOLD_RING:
			return wo.surround.start(u, q)
		Entity.Order.FOLLOW:
			return wo.follow.start(u, q)
		Entity.Order.CAST:
			return wo.abilities.start_cast(u, q)
		Entity.Order.GATHER:
			var node := wo.get_entity(q.target_id)
			if not _gather_error(u, node).is_empty():
				return false
			u.order = Entity.Order.GATHER
			u.target_id = node.id
			# Carrying something already: bank it first, as players expect.
			u.gather_phase = Entity.GatherPhase.TO_DROPOFF if u.carry_amount > 0 else Entity.GatherPhase.TO_NODE
		Entity.Order.MUTATE:
			var b := wo.get_entity(q.target_id)
			var m := wo.data.any_mutation(q.mutation_id)
			if b == null or b.constructing or m == null:
				return false
			u.order = Entity.Order.MUTATE
			u.target_id = b.id
			u.mutation_id = q.mutation_id
			u.mutation_aspect = q.mutation_aspect
			u.mutation_to = wo.mutation_rules.result_type(u, m)
		Entity.Order.ATTACK:
			var t := wo.get_entity(q.target_id)
			if not (wo.can_attack(u, t) or wo.force_attack.starts(u, t)) or not wo.vision.can_see(u.owner, t):
				return false
			u.order = Entity.Order.ATTACK
			u.attack_target = q.target_id
		Entity.Order.ENTER_TUNNEL:
			if not wo.world_tunnels._tunnel_error(u, wo.get_entity(q.target_id)).is_empty():
				return false
			u.order = Entity.Order.ENTER_TUNNEL
			u.target_id = q.target_id
		Entity.Order.BUILD:
			if q.target_id >= 0:
				var site := wo.get_entity(q.target_id)
				if site == null or not site.constructing:
					return false
				u.target_id = site.id
			u.order = Entity.Order.BUILD
			u.target_pos = q.target_pos
			u.build_type = q.build_type
	return true


func _gather_error(u: Entity, node: Entity) -> String:
	if node == null or node.kind != Entity.Kind.RESOURCE:
		return "target is not a resource node"
	if not (wo.data.units[u.type_id] as GameData.UnitDef).can_gather(node.resource_kind):
		return "this unit cannot gather %s" % node.resource_kind
	return ""


func _can_build(u: Entity, building_type: String) -> bool:
	var ud: GameData.UnitDef = wo.data.units[u.type_id]
	var bd: GameData.BuildingDef = wo.data.buildings.get(building_type)
	if bd == null or bd.faction != ud.faction or bd.build_ticks <= 0:
		return false
	# Flyers build only when tagged builder (worker bees), and never dig.
	if bd.is_tunnel():
		return ud.has_tag(GameData.TAG_DIGGER) and not ud.air
	return ud.has_tag(GameData.TAG_BUILDER)


## Checked when the order is given and again when the worker arrives, since
## the site or the bank can change in between.
func _build_order_error(u: Entity, building_type: String, pos: Vector2i) -> String:
	if not _can_build(u, building_type):
		return "this unit cannot build that"
	var missing := wo.missing_requirements(u.owner, building_type)
	if not missing.is_empty():
		return "requires %s" % wo.requirement_name(missing[0])
	var base_err := MainBase.build_error(wo, u.owner, building_type)
	if not base_err.is_empty():
		return base_err
	return wo.placement_error(building_type, pos, u.owner)


func _apply_train(cmd: Command) -> void:
	var b := wo.get_entity(cmd.target_id)
	if b != null and b.kind == Entity.Kind.BUILDING and b.owner < 0 and wo.data.buildings[b.type_id].is_mercenary():
		wo.neutral.hire(cmd, b)
		return
	if b == null or b.kind != Entity.Kind.BUILDING or b.owner != cmd.player:
		wo._reject(cmd, "target is not your building")
		return
	var bd: GameData.BuildingDef = wo.data.buildings[b.type_id]
	var ud: GameData.UnitDef = wo.data.units.get(cmd.type_id)
	if b.constructing:
		wo._reject(cmd, "building is not finished")
	elif wo.cancellation.is_demolishing(b):
		wo._reject(cmd, "building is being demolished")
	elif ud == null or not bd.produces.has(cmd.type_id):
		wo._reject(cmd, "%s cannot train %s" % [bd.name, cmd.type_id])
	elif b.production.size() >= World.MAX_PRODUCTION:
		wo._reject(cmd, "production queue is full")
	# Hero rules first: "requires a tier 3 building" is the real blocker, not
	# the supply or the bank that may also be short.
	elif not wo.heroes.summon_error(cmd.player, b, ud.id).is_empty():
		wo._reject(cmd, wo.heroes.summon_error(cmd.player, b, ud.id))
	elif not wo._can_afford(cmd.player, ud.cost):
		wo._reject(cmd, "not enough resources")
	elif not wo.has_supply_for(cmd.player, ud.supply):
		wo._reject(cmd, "not enough supply")
	else:
		wo._pay(cmd.player, ud.cost)
		b.production.append(ud.id)


func _clear_order(u: Entity) -> void:
	if u.order == Entity.Order.ENTER_TUNNEL and not u.in_tunnel:
		wo.world_tunnels._leave_line(u)
	if u.order == Entity.Order.BUILD:
		wo.construction.release(u, "reassigned")
	if u.order == Entity.Order.CAST:
		wo.abilities.on_cast_cleared(u)
	if u.order == Entity.Order.MUTATE:
		wo.mutation_rules.on_order_cleared(u)
	u.patrol.clear()
	wo.combat.cancel_windup(u)
	u.order = Entity.Order.IDLE
	u.target_id = -1
	u.timer = 0
	u.mutation_id = ""
	u.build_type = ""
	u.attack_target = -1
	u.path.clear()
	u.path_version = -1
	u.stall_ticks = 0
	u.best_dist = 0
	u.speed_cap = 0
	u.move_group = -1
	u.group_size = 1
	u.gather_slot = World.SLOT_NONE
	u.dropoff_id = -1
