## World unit behaviour per tick: approach, chase, targets near a unit, move
## arrival, and the gather, mutate, build, production and income steps.
extends RefCounted

const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const MicroOrders = preload("res://sim/micro_orders.gd")

var wo: World


func _init(world: World) -> void:
	wo = world


func _update_unit(u: Entity) -> void:
	if u.attack_cooldown > 0:
		u.attack_cooldown -= 1
	# Riders in a carrier (sim/carry.gd) only cast cast_from_carrier abilities.
	if u.hidden and wo.abilities.carry.update_rider(u):
		return
	# Stunned units (or rooted ones trying to walk) do nothing this tick.
	# (Guards skip the calls when they cannot apply: stun and root are buffs.)
	if u.ability_state != null and not u.ability_state.buffs.is_empty() and wo.abilities.blocks_update(u):
		return
	# Mid-swing units finish (or lose) the attack before doing anything else.
	if u.windup_timer > 0 and wo.combat.update_windup(u):
		return
	# Camp creeps run their own AI (aggro, leash, return home).
	if u.owner < 0 and wo.neutral.update_creep(u):
		return
	match u.order:
		Entity.Order.IDLE:
			wo._engage(u)
		Entity.Order.HOLD:
			wo._hold(u)
		Entity.Order.ATTACK:
			var t := wo.get_entity(u.attack_target)
			if t == null or not wo.can_attack(u, t):
				wo.world_orders._clear_order(u)
			elif u.encircled and not wo.abilities.taunt._taunted.has(u.id) and wo.combat.gap(u, t) > wo.data.attack_def(u.type_id).attack_range:
				# Ringed in: drop the out-of-reach target and fight the ring.
				wo.world_orders._clear_order(u)
			elif not wo.vision.can_see(u.owner, t):
				# Lost in the fog: attack-move to where it was last seen.
				var last := t.position
				wo.world_orders._clear_order(u)
				u.order = Entity.Order.ATTACK_MOVE
				u.target_pos = last
			else:
				wo._fight(u, t)
		Entity.Order.ATTACK_MOVE:
			if wo._engage(u):
				return
			if wo._move_toward(u, u.target_pos) != World.MOVING:
				_finish_move(u)
		Entity.Order.MOVE:
			if wo._move_toward(u, u.target_pos) != World.MOVING:
				_finish_move(u)
		Entity.Order.GATHER:
			_update_gather(u)
		Entity.Order.MUTATE:
			_update_mutate(u)
		Entity.Order.BUILD:
			_update_build(u)
		Entity.Order.ENTER_TUNNEL:
			wo.world_tunnels._update_tunnel(u)
		Entity.Order.CAST:
			wo.abilities.update_cast(u)
		Entity.Order.PATROL:
			MicroOrders.update_patrol(wo, u)
		Entity.Order.SURROUND, Entity.Order.HOLD_RING:
			wo.surround.update(u)
		Entity.Order.FOLLOW:
			wo.follow.update(u)


## Moves toward `target` until touching it. Returns true once touching.
func _approach(u: Entity, target: Entity) -> bool:
	if _touching(u, target, 0):
		wo._face(u, target.position)
		return true
	if target.kind == Entity.Kind.UNIT:
		wo._move_toward(u, target.position, u.radius + target.radius)
	else:
		wo._move_toward(u, target.position, 0, target)
	return _touching(u, target, 0)


## Whether u's edge is within `gap` of t's shape (circle or footprint).
func _touching(u: Entity, t: Entity, gap: int) -> bool:
	return wo._surface_dist(t, u.position) <= u.radius + gap


## One tick of walking toward `goal` (combat, abilities and patrol use this).
## `ignore_id` is the building or resource the unit walks up to, if any.
func _step_unit(u: Entity, goal: Vector2i, ignore_id: int) -> void:
	var foot := wo.get_entity(ignore_id) if ignore_id >= 0 else null
	# Walking up to the footprint itself, or to a point next to it (a
	# builder's slot): only the former is "reach the shape".
	if foot != null and (foot.kind == Entity.Kind.UNIT or goal != foot.position):
		foot = null
	wo._move_toward(u, goal, 0, foot)


## One tick of closing in on `t` until u's edge is `gap` from t's edge
## (attack range): stops exactly there instead of walking into the target.
func _chase(u: Entity, t: Entity, gap: int) -> void:
	if t.kind == Entity.Kind.UNIT:
		wo._move_toward(u, t.position, gap + u.radius + t.radius)
	else:
		wo._move_toward(u, t.position, gap, t)


## Possible targets for `u` within `r` (edge distance) of it: enemy units
## and buildings from the per-tick target index, appended to `out`. Exact
## superset of what a full entity scan would accept; empty fast when no
## hostile owner is anywhere near.
func target_candidates(u: Entity, r: int, out: Array) -> void:
	if not _enemy_near(u, r):
		return
	var p := u.position
	wo._ensure_target_index()
	for q in range(-1, wo.players.size()):
		if q == u.owner or wo.allied(q, u.owner):
			continue
		wo._target_idx.query(p, r + wo._max_unit_radius + World.INDEX_PAD, q + 2, out)
		wo._btarget_idx.query(p, r + wo._max_building_radius + World.INDEX_PAD, q + 2, out)


## Every visible unit (any owner) within about `r` of `p`, from the
## per-tick target index; callers check exact distances.
## `owner` other than -999 limits it to that owner's units.
func units_near(p: Vector2i, r: int, out: Array, owner: int = -999) -> void:
	wo._ensure_target_index()
	for q in range(-1, wo.players.size()):
		if owner == -999 or q == owner:
			wo._target_idx.query(p, r + wo._max_unit_radius + World.INDEX_PAD, q + 2, out)


## Is anything hostile to u (any other owner) within about `r` of it? One
## bounding-box test per owner set, from the start of the tick.
func _enemy_near(u: Entity, r: int) -> bool:
	var o := u.owner + 1
	if o < 0 or o >= wo._enemy_has.size() or not wo._enemy_has[o]:
		return false
	var reach := r + wo._max_target_radius + World.INDEX_PAD
	var p := u.position
	var lo := wo._enemy_lo[o]
	var hi := wo._enemy_hi[o]
	return not (p.x + reach < lo.x or p.x - reach > hi.x or p.y + reach < lo.y or p.y - reach > hi.y)


func _finish_move(u: Entity) -> void:
	var group := u.move_group
	wo.world_orders._clear_order(u)
	u.arrived_group = group
	if group >= 0:
		wo._arrived_groups[group] = true


func _update_gather(u: Entity) -> void:
	var def: GameData.UnitDef = wo.data.units[u.type_id]
	match u.gather_phase:
		Entity.GatherPhase.TO_NODE:
			var node := wo.get_entity(u.target_id)
			if node == null:
				wo.world_orders._clear_order(u)
				return
			if u.gather_slot < 0:
				# Walk up to the outer ring (passing through other workers),
				# then take the nearest free slot; with none free, wait there,
				# solid, clear of the workers harvesting on the inner ring.
				var queue_gap := 2 * u.radius + World.SLOT_GAP
				if not _touching(u, node, queue_gap + 2):
					wo._move_toward(u, node.position, queue_gap, node)
					if not _touching(u, node, queue_gap + 2):
						return
				var s := wo.world_spots._claim_slot(u, node)
				u.gather_slot = s if s >= 0 else World.SLOT_WAITING
				if s < 0:
					u.velocity = Vector2i.ZERO
					return
				wo._slot_owner[node.id * 256 + s] = u.id
			var sp := wo.world_spots._slot_point(u, node, u.gather_slot)
			if u.position != sp:
				wo.world_spots._step_to_slot(u, node, sp)
				if u.position != sp:
					return
			wo._face(u, node.position)
			u.gather_phase = Entity.GatherPhase.HARVEST
			u.timer = maxi(1, def.gather_ticks * 100 / maxi(20, 100 + wo.abilities.work_bonus(u, "gather")))
		Entity.GatherPhase.HARVEST:
			var node := wo.get_entity(u.target_id)
			if node == null:
				wo.world_orders._clear_order(u)
				return
			u.timer -= 1
			if u.timer > 0:
				return
			var amount := mini(def.gather_amount, node.resource_amount)
			node.resource_amount -= amount
			if node.resource_amount <= 0:
				node.alive = false
				wo._event("depleted", {"id": node.id})
			u.carry_resource = node.resource_kind
			u.carry_amount = amount
			u.gather_slot = World.SLOT_NONE
			u.dropoff_id = -1
			u.gather_phase = Entity.GatherPhase.TO_DROPOFF
		Entity.GatherPhase.TO_DROPOFF:
			# Nearest drop-off, chosen once per trip (not rescanned every tick).
			var drop := wo.get_entity(u.dropoff_id)
			if drop == null or drop.owner != u.owner or drop.constructing:
				drop = _nearest_dropoff(u)
				u.dropoff_id = drop.id if drop != null else -1
			if drop == null:
				wo.world_orders._clear_order(u)
			elif _approach(u, drop):
				wo.add_resources(u.owner, {u.carry_resource: u.carry_amount})
				wo._event("deposited", {"id": u.id, "player": u.owner,
					"resource": u.carry_resource, "amount": u.carry_amount})
				u.carry_amount = 0
				u.carry_resource = ""
				if wo.get_entity(u.target_id) != null:
					u.gather_phase = Entity.GatherPhase.TO_NODE
				else:
					wo.world_orders._clear_order(u)


## Nearest own finished drop-off building; ties go to the lower id.
func _nearest_dropoff(u: Entity) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e in wo._entities:
		if not e.alive or e.kind != Entity.Kind.BUILDING or e.owner != u.owner or e.constructing:
			continue
		if not wo.data.buildings[e.type_id].is_dropoff():
			continue
		var d := Fixed.dist(u.position, e.position)
		if best == null or d < best_d:
			best = e
			best_d = d
	return best


## Walk in, wait for a slot, pay, evolve: rules in mutation_rules.gd.
func _update_mutate(u: Entity) -> void:
	wo.mutation_rules.update(u)


## Walk to the site, lay the foundation or join it, then build in a slot.
## Rules in construction.gd.
func _update_build(u: Entity) -> void:
	wo.construction.update_worker(u)


func _update_production(b: Entity) -> void:
	if b.production.is_empty():
		return
	b.production_timer += 1
	var ud: GameData.UnitDef = wo.data.units[b.production[0]]
	if b.production_timer < ud.build_ticks:
		return
	b.production.pop_front()
	b.production_timer = 0
	var out := wo.spawn_unit(ud.id, b.owner, wo.world_spots._exit_point(b, ud.radius, ud.air))
	out.facing = Fixed.ANGLE_QUARTER
	wo._event("trained", {"id": out.id, "unit": ud.id, "building": b.id, "player": b.owner})
	wo.world_orders._send_along_rally(out, b)


## Per-minute income, accumulated per tick so it is exact over time and
## independent of when the building finished.
func _update_income(b: Entity) -> void:
	var income: Dictionary = wo.data.buildings[b.type_id].income
	for r: String in income:
		var acc: int = b.income_acc.get(r, 0) + income[r]
		var whole := acc / World.TICKS_PER_MINUTE
		if whole > 0:
			wo.add_resources(b.owner, {r: whole})
			acc -= whole * World.TICKS_PER_MINUTE
		b.income_acc[r] = acc
