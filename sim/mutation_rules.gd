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
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const EvolutionTree = preload("evolution_tree.gd")
const Fusion = preload("mutation_fusion.gd")
const Inputs = preload("mutation_inputs.gd")

const PROGRESS_EVENT_TICKS := Fixed.TICK_RATE

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
var _tree: EvolutionTree = null
## Several-input mutations (worker + warrior -> one unit).
var fusion: Fusion


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)
	fusion = Fusion.new(sim_world)


func tree() -> EvolutionTree:
	if _tree == null:
		_tree = EvolutionTree.new(world.data)
	return _tree


# --- Queries ---

## What gates `m` for `player` right now, as EvolutionTree.locked_reason reads it.
func state_for(player: int) -> Dictionary:
	var owned: Array[String] = []
	for e: Entity in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing and not owned.has(e.type_id):
			owned.append(e.type_id)
	owned.sort()
	var top := 0
	for r in world.heroes.heroes_of(player):
		top = maxi(top, r.level)
	return {"buildings": owned, "research": world.research_of(player), "hero_level": top,
		"phase": world.time_of_day(), "species": world.species_of(player)}


## "" when `player` meets `m`'s requirements, else the reason ("Requires Venom Nest").
func requirement_error(player: int, m: GameData.MutationDef) -> String:
	return tree().locked_reason(m.id, state_for(player))


## The step `u` takes in `building` when no mutation id is given: a type
## mutation (lowest tier), else the ascension if it qualifies, else the
## infusion. null when the building offers nothing for this unit.
func default_for(u: Entity, building: Entity) -> GameData.MutationDef:
	if u == null or building == null:
		return null
	# A type mutation the unit can take now (requirements and experience)
	# wins; a locked one only when the building offers it nothing else (so
	# the reason is shown).
	var m: GameData.MutationDef = world.data.find_mutation(u.type_id, building.type_id)
	if m != null and requirement_error(u.owner, m).is_empty() and world.evolution.experience_error(u, m).is_empty():
		return m
	# A fusion (or a tag-input step) this unit can feed.
	for f in world.data.mutations_for_building(building.type_id):
		if _takes_inputs(f) and Inputs.accepts(world.data, f, u.type_id) and requirement_error(u.owner, f).is_empty():
			return f
	if not _can_evolve_freely(u, building):
		return m
	for f: GameData.SuperFormDef in _super_forms_at(building.type_id):
		if world.evolution.ascend_error(u, f).is_empty():
			return world.data.evo_steps[GameData.ASCEND_PREFIX + f.id]
	var inf: GameData.MutationDef = world.data.infusion_at(building.type_id)
	return inf if inf != null else m


## `mutation_id` for `u` in `building` (empty id = default_for), or null when
## the step does not apply to this unit there.
func resolve(u: Entity, building: Entity, mutation_id: String) -> GameData.MutationDef:
	if building == null:
		return null
	if mutation_id.is_empty():
		return default_for(u, building)
	var m: GameData.MutationDef = world.data.any_mutation(mutation_id)
	if m == null or m.building != building.type_id:
		return null
	if m.is_any_source():
		return m if _can_evolve_freely(u, building) else null
	if _takes_inputs(m):
		return m if Inputs.accepts(world.data, m, u.type_id) else null
	return m if m.from_unit == u.type_id else null


## Why `u` may not take `m` in `building` ("" = it may). Checked when the
## order is given and again at the door.
func order_error(u: Entity, building: Entity, m: GameData.MutationDef, aspect := "") -> String:
	if building == null or building.kind != Entity.Kind.BUILDING or building.owner != u.owner:
		return "target is not your building"
	if building.constructing:
		return "building is not finished"
	if m == null:
		return "no mutation for %s in %s" % [u.type_id, building.type_id]
	var why := requirement_error(u.owner, m)
	if not why.is_empty():
		return why
	# Building tier gates from the unit roster (MutationDef.requires).
	var missing: Array[String] = world.mutation_missing(u.owner, m)
	if not missing.is_empty():
		return "requires %s" % world.data.buildings[missing[0]].name
	why = world.evolution.experience_error(u, m)
	if not why.is_empty():
		return "Needs experience: " + why
	match m.kind:
		GameData.MUTATION_INFUSE:
			var g: Dictionary = world.evolution.gain_preview(u, building.type_id, [] as Array[String], aspect)
			if (g["gained"] as Array).is_empty() and (g["ranked"] as Array).is_empty() and String(g["aspect"]).is_empty():
				return "nothing more to gain in the %s" % world.data.buildings[building.type_id].name
		GameData.MUTATION_ASCEND:
			var f: GameData.SuperFormDef = world.data.super_forms[m.super_form]
			var e: String = world.evolution.ascend_error(u, f)
			if not e.is_empty():
				return e
			if world.evolution.super_count(u.owner, f) >= f.cap:
				return "%s limit reached (%d)" % [f.name, f.cap]
	return ""


## What `m` costs `u`: an infusion's trait ranks cost more each rank (rank
## r of a trait costs r times its base); other steps cost their data price.
func cost_for(u: Entity, m: GameData.MutationDef) -> Dictionary:
	if m.kind != GameData.MUTATION_INFUSE:
		return m.cost
	var out := {}
	for t in world.data.traits_of_building(m.building):
		var next := (u.evolution.rank_of(t.id) if u.evolution != null else 0) + 1
		if next > t.max_rank:
			continue
		for r: String in t.cost:
			out[r] = int(out.get(r, 0)) + t.cost[r] * next
	return out if not out.is_empty() else m.cost


## Every step `u` could take in `b`: its type mutations, the ascension and the
## infusion (whether or not their requirements are met yet).
func steps_at(u: Entity, b: Entity) -> Array[GameData.MutationDef]:
	var out: Array[GameData.MutationDef] = []
	for m in world.data.mutations_for_building(b.type_id):
		var fits: bool = Inputs.accepts(world.data, m, u.type_id) if _takes_inputs(m) else m.from_unit == u.type_id
		if fits and world.data.available_to_species(m.id, world.species_of(u.owner)):
			out.append(m)
	if _can_evolve_freely(u, b):
		for f in _super_forms_at(b.type_id):
			out.append(world.data.evo_steps[GameData.ASCEND_PREFIX + f.id])
		var inf: GameData.MutationDef = world.data.infusion_at(b.type_id)
		if inf != null:
			out.append(inf)
	return out


## The unit type `u` comes out as from `m`.
func result_type(u: Entity, m: GameData.MutationDef) -> String:
	if m.kind == GameData.MUTATION_ASCEND:
		return world.evolution.super_variant(u, world.data.super_forms[m.super_form])
	if _takes_inputs(m):
		return m.outputs[0]["unit"]
	return m.result_for(u.type_id)


## Supply a mutating unit counts (supply_used): its result, or a fusion's share.
func supply_of(e: Entity) -> int:
	if e.fusion_group >= 0:
		return fusion.supply_of(e, world.data.any_mutation(e.mutation_id))
	return (world.data.units[e.mutation_to] as GameData.UnitDef).supply


## Units inside `building` right now.
func occupants(building: Entity) -> int:
	var n := 0
	for e: Entity in world.entities():
		# A fusion group fills one slot (its carrier).
		if e.mutating and e.target_id == building.id and (e.fusion_group < 0 or e.fusion_group == e.id):
			n += 1
	return n


func has_free_slot(building: Entity) -> bool:
	var slots: int = (world.data.buildings[building.type_id] as GameData.BuildingDef).mutation_slots
	return slots <= 0 or occupants(building) < slots


# --- Commands ---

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

## Steps that name their inputs (fusions, or one tag such as "fighter")
## instead of a from_unit.
static func _takes_inputs(m: GameData.MutationDef) -> bool:
	return m.kind == GameData.MUTATION_TYPE and (m.is_fusion() or m.from_unit.is_empty())


## Fighters of the building's faction may infuse and ascend; workers mutate
## by type only, heroes evolve by level, super forms are finished.
func _can_evolve_freely(u: Entity, building: Entity) -> bool:
	var ud: GameData.UnitDef = world.data.units[u.type_id]
	var bd: GameData.BuildingDef = world.data.buildings[building.type_id]
	return ud.faction == bd.faction and not ud.has_tag(GameData.TAG_WORKER) and not ud.has_tag(GameData.TAG_HERO) \
		and not ud.has_tag(GameData.TAG_HERO_FORM) and not ud.has_tag(GameData.TAG_SUPER) \
		and not ud.has_tag(GameData.TAG_INVULNERABLE)


func _super_forms_at(building_type: String) -> Array[GameData.SuperFormDef]:
	var out: Array[GameData.SuperFormDef] = []
	var keys: Array = world.data.super_forms.keys()
	keys.sort()
	for k: String in keys:
		if (world.data.super_forms[k] as GameData.SuperFormDef).building == building_type:
			out.append(world.data.super_forms[k])
	return out


## The player's finished buildings a group may spread over: those of the
## clicked building's type (or the mutation's building when none was clicked).
func _candidates(cmd: Command, target: Entity, first: Entity) -> Array[Entity]:
	var type_id := ""
	if target != null and target.kind == Entity.Kind.BUILDING and target.owner == cmd.player:
		type_id = target.type_id
	else:
		var m: GameData.MutationDef = world.data.any_mutation(cmd.mutation_id)
		if m != null:
			type_id = m.building
	var out: Array[Entity] = []
	if type_id.is_empty():
		return out
	if target != null and target.type_id == type_id and cmd.unit_ids.size() == 1:
		out.append(target)
		return out
	for e: Entity in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == cmd.player and e.type_id == type_id and not e.constructing:
			out.append(e)
	if out.is_empty() and target != null and target.type_id == type_id:
		out.append(target)   # unfinished: order_error says so
	return out


## Nearest building with a free slot (the anchor wins ties); with no free
## slot anywhere, queue at the anchor.
func _pick_building(u: Entity, anchor: Entity, candidates: Array[Entity], load: Dictionary) -> Entity:
	var best: Entity = null
	var best_d := 0
	for b in candidates:
		var slots: int = (world.data.buildings[b.type_id] as GameData.BuildingDef).mutation_slots
		if slots > 0 and int(load[b.id]) >= slots:
			continue
		if slots <= 0:
			return anchor
		var d := Fixed.dist(u.position, b.position)
		if best == null or d < best_d or (d == best_d and b == anchor):
			best = b
			best_d = d
	return best if best != null else anchor
