## Mutation rules, first layer (sim/mutation_rules.gd extends it): state,
## requirement and order checks, costs, steps and results, building slots,
## and choosing a building for a command.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Command = preload("../command.gd")
const EvolutionTree = preload("../evolution_tree.gd")
const Fusion = preload("../mutation_fusion.gd")
const Inputs = preload("../mutation_inputs.gd")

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
		return "requires %s" % world.requirement_name(missing[0])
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
