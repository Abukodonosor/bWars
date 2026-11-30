## World commands: one Command applied to the sim (validation, then orders),
## the commandable units of a command and the order it starts.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const MicroOrders = preload("res://sim/micro_orders.gd")
const PlacementRules = preload("res://sim/placement_rules.gd")

var wo: World


func _init(world: World) -> void:
	wo = world


func _apply(cmd: Command) -> void:
	# Commands come from clients, replays and the network: validate the
	# envelope before any handler indexes players[] (players[-1] would read
	# the last player's bank in GDScript) or loops over the ids.
	if cmd.player < 0 or cmd.player >= wo.players.size():
		wo._reject(cmd, "unknown player")
		return
	if cmd.type < 0 or cmd.type >= Command.Type.size():
		wo._reject(cmd, "unknown command")
		return
	if cmd.unit_ids.size() > World.MAX_COMMAND_UNITS:
		wo._reject(cmd, "too many units in one command")
		return
	match cmd.type:
		Command.Type.DEBUG:
			if wo.sandbox:
				wo.debug.apply(cmd)
			else:
				wo._reject(cmd, "debug commands need sandbox mode")
		Command.Type.SET_RALLY, Command.Type.CLEAR_RALLY:
			wo.world_orders._apply_rally(cmd)
		Command.Type.STOP:
			for u in _commandable_units(cmd):
				u.queue.clear()
				wo.world_orders._clear_order(u)
		Command.Type.TRAIN:
			wo.world_orders._apply_train(cmd)
		Command.Type.BURROW:
			wo._apply_burrow(cmd)
		Command.Type.LINK_TUNNEL:
			wo.world_tunnels._apply_link(cmd)
		Command.Type.MUTATE:
			wo.mutation_rules.apply_command(cmd)
		Command.Type.CANCEL_MUTATE:
			wo.mutation_rules.apply_cancel(cmd)
		Command.Type.CANCEL_BUILD:
			var reason := wo.construction.cancel(cmd.player, wo.get_entity(cmd.target_id))
			if not reason.is_empty():
				wo._reject(cmd, reason)
		Command.Type.CANCEL_QUEUE_SLOT, Command.Type.CANCEL_UPGRADE, Command.Type.DEMOLISH:
			var b := wo.get_entity(cmd.target_id)
			var why: String
			match cmd.type:
				Command.Type.CANCEL_QUEUE_SLOT:
					why = wo.cancellation.cancel_queue_slot(cmd.player, b, cmd.amount)
				Command.Type.CANCEL_UPGRADE:
					why = wo.cancellation.cancel_upgrade(cmd.player, b)
				_:
					why = wo.cancellation.demolish(cmd.player, b)
			if not why.is_empty():
				wo._reject(cmd, why)
		Command.Type.COLLAPSE_TUNNEL:
			var e := wo.get_entity(cmd.target_id)
			if e == null or e.owner != cmd.player or not wo.world_tunnels._is_entrance(e):
				wo._reject(cmd, "not your tunnel entrance")
			else:
				wo.world_tunnels._collapse(e)
		Command.Type.LEARN, Command.Type.AUTOCAST:
			wo.abilities.apply_command(cmd)
		Command.Type.REVIVE:
			wo.heroes.apply_revive(cmd)
		Command.Type.PICKUP:
			wo.loot.apply_command(cmd)
		Command.Type.SET_FOG:
			if not wo.vision.allow_reveal:
				wo._reject(cmd, "map reveal is not allowed in this match")
			else:
				wo.vision.reveal_map = cmd.type_id == "reveal"
				wo._event("fog_changed", {"player": cmd.player, "reveal": wo.vision.reveal_map})
		Command.Type.HIRE:
			wo.heroes.apply_hire(cmd)
		Command.Type.RESEARCH:
			wo.research_sys.apply(cmd)
		_:
			if cmd.type == Command.Type.CAST and wo.abilities.try_toggle(cmd):
				return
			var orders: Array = []
			for u in _commandable_units(cmd):
				var q := _order_from(cmd, u)
				if q == null:
					continue
				if cmd.queued and q.order == Entity.Order.PATROL and MicroOrders.extend_patrol(u, q.target_pos):
					continue
				orders.append([u, q])
			if cmd.type == Command.Type.MOVE or cmd.type == Command.Type.ATTACK_MOVE:
				wo.world_spots._plan_formation(cmd, orders)
			for pair: Array in orders:
				_give_order(cmd, pair[0], pair[1])


## Shift appends to a busy unit's queue; otherwise the order replaces it.
func _give_order(cmd: Command, u: Entity, q: Entity.QueuedOrder) -> void:
	var busy := u.order != Entity.Order.IDLE or not u.queue.is_empty()
	if cmd.queued and busy:
		if u.queue.size() >= Entity.MAX_QUEUE:
			wo._reject(cmd, "order queue full")
		else:
			u.queue.append(q)
	else:
		u.queue.clear()
		wo.world_orders._start_order(u, q)


## Units in the command that the issuing player may control right now.
func _commandable_units(cmd: Command) -> Array[Entity]:
	var out: Array[Entity] = []
	var seen := {}
	for id in cmd.unit_ids:
		# A repeated id would give the same unit two orders (and count twice
		# in a formation or a build crew).
		if seen.has(id):
			continue
		seen[id] = true
		var u := wo.get_entity(id)
		if u == null or not u.is_unit() or u.owner != cmd.player:
			wo._reject(cmd, "unit %d not controllable" % id)
		elif u.mutating:
			wo._reject(cmd, "unit is mutating")
		elif u.in_tunnel:
			wo._reject(cmd, "unit is in a tunnel")
		elif u.burrowed and cmd.type != Command.Type.BURROW and cmd.type != Command.Type.STOP:
			wo._reject(cmd, "unit is burrowed")
		else:
			out.append(u)
	return out


## Validates a command for one unit and turns it into an order record, or
## returns null (and emits a rejection).
func _order_from(cmd: Command, u: Entity) -> Entity.QueuedOrder:
	var q := Entity.QueuedOrder.new()
	q.target_pos = cmd.target_pos
	q.target_id = cmd.target_id
	if cmd.type == Command.Type.MOVE or cmd.type == Command.Type.ATTACK_MOVE or cmd.type == Command.Type.PATROL \
			or cmd.type == Command.Type.CAST:
		# A point off the map (minimap edge, out-of-map rally, a bad peer)
		# walks to the nearest point on it; far-off int32 targets would also
		# overflow target - position.
		q.target_pos = wo.clamp_to_map(cmd.target_pos)
	var reason := ""
	match cmd.type:
		Command.Type.MOVE:
			q.order = Entity.Order.MOVE
		Command.Type.ATTACK_MOVE:
			q.order = Entity.Order.ATTACK_MOVE
		Command.Type.PATROL:
			q.order = Entity.Order.PATROL
		Command.Type.CAST:
			q.order = Entity.Order.CAST
			q.ability_id = cmd.ability_id
			reason = wo.abilities.order_error(cmd, u)
		Command.Type.GATHER:
			q.order = Entity.Order.GATHER
			reason = wo.world_orders._gather_error(u, wo.get_entity(cmd.target_id))
		Command.Type.HOLD:
			q.order = Entity.Order.HOLD
		Command.Type.SURROUND, Command.Type.HOLD_RING:
			q.order = Entity.Order.SURROUND if cmd.type == Command.Type.SURROUND else Entity.Order.HOLD_RING
			reason = wo.surround.order_error(cmd.player, u, wo.get_entity(cmd.target_id))
		Command.Type.FOLLOW:
			q.order = Entity.Order.FOLLOW
			reason = wo.follow.order_error(cmd.player, u, wo.get_entity(cmd.target_id))
		Command.Type.ATTACK:
			q.order = Entity.Order.ATTACK
			var t := wo.get_entity(cmd.target_id)
			var forced := t != null and not wo.is_hostile(cmd.player, t.owner)
			if forced and not wo.force_attack.can_force_attack(u, t, cmd.force):
				reason = "cannot attack a friendly target"
			elif not (wo.force_attack.order_ok(u, t) if forced else wo.can_attack(u, t)):
				reason = "cannot attack that"
			elif not wo.vision.can_see(cmd.player, t):
				reason = "target is not visible"
			elif forced:
				wo.force_attack.register(u, t.id)
		Command.Type.ENTER_TUNNEL:
			q.order = Entity.Order.ENTER_TUNNEL
			reason = wo.world_tunnels._tunnel_error(u, wo.get_entity(cmd.target_id))
		Command.Type.BUILD:
			q.order = Entity.Order.BUILD
			if cmd.target_id >= 0:
				var site := wo.get_entity(cmd.target_id)
				if site == null or site.kind != Entity.Kind.BUILDING or site.owner != cmd.player or not site.constructing:
					reason = "nothing to build there"
				elif not wo.world_orders._can_build(u, site.type_id):
					reason = "this unit cannot build that"
			else:
				q.build_type = cmd.type_id
				reason = wo.world_orders._build_order_error(u, cmd.type_id, cmd.target_pos)
				q.target_pos = PlacementRules.snap(wo, u.owner, cmd.type_id, cmd.target_pos)
		_:
			reason = "unsupported command"
	if not reason.is_empty():
		wo._reject(cmd, reason)
		return null
	return q
