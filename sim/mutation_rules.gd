## Mutation as one rule set: any unit (workers and fighters alike) walks into
## a building and comes out evolved. Owned by the World; split out like
## construction.gd so the rules sit in one place.
##
## Three kinds of step (GameData.MutationDef.kind):
##   type      data/mutations: from_unit -> to_unit (worker -> Soldier, Soldier -> Major)
##   infuse    any fighter keeps its type and gains the building's traits/aspect
##   ascend    a unit that visited every mutation building becomes the super form
##
## Flow: the order is checked when given (building, requirements, cap); the
## unit walks to the door; a building with mutation_slots full makes it wait
## in a first-come queue; on entry the cost is paid (so cancelling the walk is
## free) and supply checked for the difference; the unit hides for the step's
## time; then the new unit appears at the exit with the old HP ratio, the
## evolution record (sim/evolution.gd) carried and extended, fresh cooldowns,
## abilities and orders. Cancel inside refunds everything and lets the old
## unit out. Events: mutation_queued, mutation_started, mutation_progress
## (once a second), mutation_finished {old_id, new_id} (+ legacy "mutated"),
## mutation_cancelled, mutation_lost.
extends "mutation_rules/mutation_rules_base.gd"

## MUTATE for one or many units. Several units spread over the player's
## buildings of that type: each takes the nearest one with a free slot (the
## clicked one first), and when every slot is taken they queue at the clicked
## building. Each unit resolves its own step, so a mixed selection evolves
## per type.
func apply_command(cmd: Command) -> void:
	var target: Entity = world.get_entity(cmd.target_id)
	var units: Array[Entity] = world._commandable_units(cmd)
	if units.is_empty():
		return
	var candidates := _candidates(cmd, target, units[0])
	if candidates.is_empty():
		world._reject(cmd, "target is not your building")
		return
	var anchor: Entity = target if target != null and candidates.has(target) else candidates[0]
	units.sort_custom(func(a: Entity, b: Entity) -> bool:
		var da := Fixed.dist(a.position, anchor.position)
		var db := Fixed.dist(b.position, anchor.position)
		return da < db or (da == db and a.id < b.id))
	var load := {}
	for b in candidates:
		load[b.id] = occupants(b) + b.mutation_waiting.size()
	for u in units:
		var b := _pick_building(u, anchor, candidates, load)
		var m := resolve(u, b, cmd.mutation_id)
		if m == null or m.is_fusion():
			# A fusion's inputs must meet in one building: the clicked one.
			b = anchor
			m = resolve(u, b, cmd.mutation_id)
		var why := order_error(u, b, m, cmd.aspect)
		if not why.is_empty():
			world._reject(cmd, why)
			continue
		load[b.id] = int(load[b.id]) + 1
		var q := Entity.QueuedOrder.new()
		q.order = Entity.Order.MUTATE
		q.target_id = b.id
		q.target_pos = b.position
		q.mutation_id = m.id
		q.mutation_aspect = cmd.aspect
		world._give_order(cmd, u, q)


## Cancel: units inside come out refunded; units walking or queued just stop.
func apply_cancel(cmd: Command) -> void:
	for id in cmd.unit_ids:
		var u: Entity = world.get_entity(id)
		if u == null or not u.is_unit() or u.owner != cmd.player:
			world._reject(cmd, "unit %d not controllable" % id)
			continue
		if u.order != Entity.Order.MUTATE:
			# A pupa (cocoon) is cancelled in place: back to the larva.
			world.metamorphosis.cancel(u)
			continue
		var building: Entity = world.get_entity(u.target_id)
		var m: GameData.MutationDef = world.data.any_mutation(u.mutation_id)
		var refund := {}
		if u.fusion_held or u.fusion_group >= 0:
			var mid: String = m.id if m != null else ""
			refund = fusion.cancel(u, building)
			world._event("mutation_cancelled", {"id": u.id, "player": u.owner, "mutation": mid,
				"building": building.id if building != null else -1, "refund": refund})
			continue
		if u.mutating:
			refund = u.mutation_paid.duplicate()
			world.add_resources(u.owner, refund)
			u.mutation_paid = {}
			u.mutating = false
			u.hidden = false
			if building != null:
				var ud: GameData.UnitDef = world.data.units[u.type_id]
				u.position = world._exit_point(building, ud.radius, ud.air)
		world._event("mutation_cancelled", {"id": u.id, "player": u.owner, "mutation": m.id if m != null else "",
			"building": u.target_id, "refund": refund})
		world._clear_order(u)


# --- Per tick ---

func update(u: Entity) -> void:
	var building: Entity = world.get_entity(u.target_id)
	var m: GameData.MutationDef = world.data.any_mutation(u.mutation_id)
	if building == null:
		# Building gone: a unit inside dies with it, one outside just stops.
		if u.mutating or u.fusion_held:
			u.alive = false
			world._event("mutation_lost", {"id": u.id, "mutation": m.id, "player": u.owner})
		else:
			world._clear_order(u)
		return
	if u.mutating:
		if u.fusion_group >= 0:
			fusion.progress(u, building, m)
		else:
			_progress(u, building, m)
		return
	if u.fusion_held:
		fusion.update_held(u, building, m)
		return
	if not world._approach(u, building):
		return
	if m.is_fusion():
		fusion.arrive(u, building, m)
		return
	# At the door: wait for a slot, first come first served.
	var first_in_line := building.mutation_waiting.is_empty() or building.mutation_waiting[0] == u.id
	if not has_free_slot(building) or not first_in_line:
		if not building.mutation_waiting.has(u.id):
			building.mutation_waiting.append(u.id)
			u.mutation_waiting_door = true
			world._event("mutation_queued", {"id": u.id, "player": u.owner, "building": building.id,
				"mutation": m.id, "position": building.mutation_waiting.size()})
		return
	_enter(u, building, m)


func _enter(u: Entity, building: Entity, m: GameData.MutationDef) -> void:
	_leave_line(u, building)
	var why := order_error(u, building, m, u.mutation_aspect)
	if not why.is_empty():
		world._reject_unit(u, why)
		world._clear_order(u)
		return
	var cost := cost_for(u, m)
	if not world._can_afford(u.owner, cost):
		world._reject_unit(u, "not enough resources")
		world._clear_order(u)
		return
	var to_type := result_type(u, m)
	var extra: int = world.data.units[to_type].supply - world.data.units[u.type_id].supply
	if not world.has_supply_for(u.owner, extra):
		world._reject_unit(u, "not enough supply")
		world._clear_order(u)
		return
	world._pay(u.owner, cost)
	u.mutation_paid = cost.duplicate()
	u.queue.clear()
	u.mutation_to = to_type
	u.mutating = true
	u.hidden = true
	u.position = building.position
	u.velocity = Vector2i.ZERO
	u.timer = m.ticks
	world._event("mutation_started", {"id": u.id, "player": u.owner, "mutation": m.id, "building": building.id,
		"to_unit": to_type, "total": m.ticks})


func _progress(u: Entity, building: Entity, m: GameData.MutationDef) -> void:
	u.timer -= 1
	if u.timer > 0:
		if (m.ticks - u.timer) % PROGRESS_EVENT_TICKS == 0:
			world._event("mutation_progress", {"id": u.id, "player": u.owner, "mutation": m.id,
				"building": building.id, "elapsed": m.ticks - u.timer, "total": m.ticks})
		return
	_finish(u, building, m)


## Out comes the new unit: HP ratio kept (keep_hp_pct), evolution record
## carried and extended, fresh cooldowns and orders. An infusion keeps the
## same entity (same id), so groups and selection need no re-binding.
func _finish(u: Entity, building: Entity, m: GameData.MutationDef) -> void:
	var rec = world.evolution.next_record(u.evolution, m, building.type_id, u.mutation_aspect)
	var xp = u.evo_xp.consumed(m.consume_pct, world.tick) if u.evo_xp != null else null
	var old_max: int = maxi(1, world.max_hp(u))
	var old_hp: int = u.hp
	var to_type := u.mutation_to
	var to_def: GameData.UnitDef = world.data.units[to_type]
	var exit: Vector2i = world._exit_point(building, to_def.radius, to_def.air)
	var out: Entity
	if to_type == u.type_id:
		out = u
		u.mutating = false
		u.hidden = false
		u.position = exit
		world._clear_order(u)
		# Old record off first so the HP ratio below uses the new maximum.
		u.evolution = null
	else:
		out = world.spawn_unit(to_type, u.owner, exit)
		u.alive = false
	world.evolution.attach(out, rec)
	if xp != null:
		out.evo_xp = xp
	out.mutation_paid = {}
	var new_max: int = maxi(1, world.max_hp(out))
	if m.keep_hp_pct:
		out.hp = clampi(new_max * old_hp / old_max, 1, new_max)
	else:
		out.hp = new_max
	if out.ability_state != null:
		out.ability_state.mana_milli = world.abilities.max_mana(out) * 1000
	# Rally routes (fix/playable): the new unit walks the building's route.
	world._send_along_rally(out, building)
	world._event("mutated", {"from_id": u.id, "to_id": out.id, "mutation": m.id})
	world._event("mutation_finished", {"old_id": u.id, "new_id": out.id, "player": out.owner, "mutation": m.id,
		"building": building.id, "unit": to_type, "aspect": rec.dominant()})


## Leaves the building's door queue (entered, cancelled, re-ordered, died).
func _leave_line(u: Entity, building: Entity) -> void:
	if building != null:
		building.mutation_waiting.erase(u.id)
	u.mutation_waiting_door = false


func on_order_cleared(u: Entity) -> void:
	if u.mutation_waiting_door:
		_leave_line(u, world.get_entity(u.target_id))
	if u.fusion_held:
		# A new order for a held unit: it steps out of the input buffer.
		fusion.release(u, world.get_entity(u.target_id))
	u.mutation_to = ""
	u.mutation_aspect = ""


# --- Internals ---
