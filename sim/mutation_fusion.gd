## Fusion: mutations with several inputs (a worker and a warrior go in, one
## stronger unit comes out). Owned by MutationRules; rules in one place.
##
## Units ordered into a fusion walk to the door and are held inside the
## building's input buffer (hidden, still the player's: cancel or a new order
## lets them out; MutationDef.input_timeout lets them out by itself). When the
## held units fill every input (mutation_inputs.assign) and a slot is free,
## the cost is paid, the supply difference checked, and the group mutates as
## one: the first unit is the carrier (it holds the timer), the others wait.
## At the end every input is consumed and the outputs appear with the
## combined evolution record (MutationDef.combine) and experience.
## Events: fusion_waiting {building, mutation, text}, fusion_timeout, fused.
extends RefCounted

const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Inputs = preload("mutation_inputs.gd")

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


## A unit reached the door of `b` for fusion `m`: hold it and try to start.
func arrive(u: Entity, b: Entity, m: GameData.MutationDef) -> void:
	var why: String = world.mutation_rules.order_error(u, b, m, u.mutation_aspect)
	if not why.is_empty():
		world._reject_unit(u, why)
		world._clear_order(u)
		return
	u.fusion_held = true
	u.fusion_since = world.tick
	u.hidden = true
	u.position = b.position
	u.velocity = Vector2i.ZERO
	u.queue.clear()
	b.fusion_buffer.append(u.id)
	if not try_start(b, m) and u.fusion_held:
		var a := Inputs.assign(world.data, m, _held(b, m))
		world._event("fusion_waiting", {"id": u.id, "player": u.owner, "building": b.id, "mutation": m.id,
			"text": Inputs.missing_text(world.data, a["missing"])})


## A held unit's tick: give up after the timeout.
func update_held(u: Entity, b: Entity, m: GameData.MutationDef) -> void:
	if m.input_timeout > 0 and world.tick - u.fusion_since >= m.input_timeout:
		world._event("fusion_timeout", {"id": u.id, "player": u.owner, "building": b.id, "mutation": m.id})
		release(u, b)
	elif b.fusion_buffer.size() > 0 and b.fusion_buffer[0] == u.id:
		try_start(b, m)


## Starts `m` in `b` when the held units fill its inputs. True if started.
func try_start(b: Entity, m: GameData.MutationDef) -> bool:
	var a := Inputs.assign(world.data, m, _held(b, m))
	if not a["ok"] or not world.mutation_rules.has_free_slot(b):
		return false
	var used: Array[int] = []
	used.assign(a["used"])
	var units: Array[Entity] = []
	var in_supply := 0
	for id in used:
		var e: Entity = world.get_entity(id)
		units.append(e)
		in_supply += (world.data.units[e.type_id] as GameData.UnitDef).supply
	var owner: int = units[0].owner
	if not world._can_afford(owner, m.cost) or not world.has_supply_for(owner, Inputs.output_supply(world.data, m) - in_supply):
		for e in units:
			world._reject_unit(e, "not enough resources" if not world._can_afford(owner, m.cost) else "not enough supply")
			release(e, b)
		return false
	world._pay(owner, m.cost)
	var carrier: Entity = units[0]
	carrier.mutation_paid = m.cost.duplicate()
	for e in units:
		b.fusion_buffer.erase(e.id)
		e.fusion_held = false
		e.mutating = true
		e.fusion_group = carrier.id
		e.timer = m.ticks
		e.mutation_to = e.type_id
	carrier.mutation_to = m.outputs[0]["unit"]
	world._event("mutation_started", {"id": carrier.id, "player": owner, "mutation": m.id, "building": b.id,
		"to_unit": carrier.mutation_to, "total": m.ticks, "inputs": used})
	return true


## Supply a fusing unit counts: the carrier counts all outputs, the others 0.
func supply_of(e: Entity, m: GameData.MutationDef) -> int:
	return Inputs.output_supply(world.data, m) if e.fusion_group == e.id else 0


## Carrier tick (the other inputs just wait). Returns true when done.
func progress(u: Entity, b: Entity, m: GameData.MutationDef) -> void:
	if u.fusion_group != u.id:
		return
	u.timer -= 1
	for e in members(u.id):
		e.timer = u.timer
	if u.timer > 0:
		if (m.ticks - u.timer) % world.mutation_rules.PROGRESS_EVENT_TICKS == 0:
			world._event("mutation_progress", {"id": u.id, "player": u.owner, "mutation": m.id, "building": b.id,
				"elapsed": m.ticks - u.timer, "total": m.ticks})
		return
	_finish(u, b, m)


func members(carrier_id: int) -> Array[Entity]:
	var out: Array[Entity] = []
	for e: Entity in world.entities():
		if e.alive and e.fusion_group == carrier_id:
			out.append(e)
	return out


## Cancel: held units come out; a running fusion lets every input out and
## refunds the carrier's payment.
func cancel(u: Entity, b: Entity) -> Dictionary:
	if u.fusion_held:
		release(u, b)
		return {}
	var refund := {}
	var carrier: Entity = world.get_entity(u.fusion_group)
	if carrier != null:
		refund = carrier.mutation_paid.duplicate()
		world.add_resources(carrier.owner, refund)
	for e in members(u.fusion_group):
		e.mutating = false
		e.fusion_group = -1
		e.mutation_paid = {}
		release(e, b)
	return refund


## Lets a held (or cancelled) unit out of `b`, idle.
func release(u: Entity, b: Entity) -> void:
	if b != null:
		b.fusion_buffer.erase(u.id)
		var ud: GameData.UnitDef = world.data.units[u.type_id]
		u.position = world._exit_point(b, ud.radius, ud.air)
	u.fusion_held = false
	u.hidden = false
	world._clear_order(u)


func _finish(carrier: Entity, b: Entity, m: GameData.MutationDef) -> void:
	var inputs := members(carrier.id)
	var rec = world.evolution.next_record(_combine_records(inputs, m.combine), m, b.type_id, carrier.mutation_aspect)
	var best := _best(inputs)
	var xp = best.evo_xp if m.combine == "warrior" and best != null else _combine_xp(inputs, m.combine)
	var outs: Array[int] = []
	for o: Dictionary in m.outputs:
		var od: GameData.UnitDef = world.data.units[o["unit"]]
		for i in int(o["count"]):
			var out: Entity = world.spawn_unit(od.id, carrier.owner, world._exit_point(b, od.radius, od.air))
			world.evolution.attach(out, rec.copy())
			out.hp = world.max_hp(out)
			if xp != null:
				out.evo_xp = xp.consumed(m.consume_pct, world.tick)
			outs.append(out.id)
			# Fused units follow the building's rally route like any new unit.
			world._send_along_rally(out, b)
	var ids: Array[int] = []
	for e in inputs:
		ids.append(e.id)
		e.alive = false
	world._event("mutated", {"from_id": carrier.id, "to_id": outs[0], "mutation": m.id})
	world._event("mutation_finished", {"old_id": carrier.id, "new_id": outs[0], "player": carrier.owner,
		"mutation": m.id, "building": b.id, "unit": m.outputs[0]["unit"], "aspect": rec.dominant()})
	world._event("fused", {"inputs": ids, "outputs": outs, "player": carrier.owner, "mutation": m.id, "building": b.id})


## Held units of `b` waiting for `m`, as [[id, type]] in arrival order.
func _held(b: Entity, m: GameData.MutationDef) -> Array:
	var out: Array = []
	for id in b.fusion_buffer:
		var e: Entity = world.get_entity(id)
		if e != null and e.alive and e.fusion_held and e.mutation_id == m.id:
			out.append([e.id, e.type_id])
	return out


## The record the output starts from: the best fighter's ("warrior": most
## buildings visited, then most traits, then lowest id), or each trait rank,
## aspect point and visit merged by max or sum.
func _combine_records(inputs: Array[Entity], rule: String):
	var best_e := _best(inputs)
	var best = best_e.evolution if best_e != null else null
	if rule == "warrior" or best == null:
		return best.copy() if best != null else null
	var out = best.copy()
	for e in inputs:
		if e == best_e or e.evolution == null:
			continue
		for b in e.evolution.visited:
			if not out.visited.has(b):
				out.visited.append(b)
		for t: String in e.evolution.traits:
			out.traits[t] = maxi(int(out.traits.get(t, 0)), int(e.evolution.traits[t]))
		for a: String in e.evolution.aspects:
			var p: int = e.evolution.aspects[a]
			out.aspects[a] = int(out.aspects.get(a, 0)) + p if rule == "sum" else maxi(int(out.aspects.get(a, 0)), p)
	out.cached_bonus = null
	return out


## The most evolved input (most buildings, then traits; inputs are in id order).
func _best(inputs: Array[Entity]) -> Entity:
	var best: Entity = null
	for e in inputs:
		if e.evolution == null:
			continue
		if best == null or e.evolution.distinct() > best.evolution.distinct() \
				or (e.evolution.distinct() == best.evolution.distinct() and e.evolution.traits.size() > best.evolution.traits.size()):
			best = e
	return best


func _combine_xp(inputs: Array[Entity], rule: String):
	var out = null
	for e in inputs:
		if e.evo_xp == null:
			continue
		if out == null:
			out = e.evo_xp.consumed(0, world.tick)
			continue
		for s in ["hits", "kills", "battles", "damage_dealt", "damage_taken", "heals_done"]:
			var v: int = e.evo_xp.get(s)
			out.set(s, out.get(s) + v if rule == "sum" else maxi(int(out.get(s)), v))
		out.alive_since = mini(out.alive_since, e.evo_xp.alive_since)
	return out
