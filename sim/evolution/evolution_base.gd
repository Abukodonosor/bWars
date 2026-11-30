## Evolution, first layer (sim/evolution.gd extends it): state, the Bonus
## record and how it is built, element and combo lookups, names, ascension
## progress and picking the next aspect.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const EvoRecord = preload("../evo_record.gd")
const EvoExperience = preload("../evo_experience.gd")

## Display labels for experience stats ("Hits 6/10").
const EXP_LABELS := {"hits": "Hits", "kills": "Kills", "battles": "Battles", "damage_dealt": "Damage dealt",
	"damage_taken": "Damage taken", "heals_done": "Healing", "time_alive": "Time alive"}

## Untyped: world.gd preloads this file. Weak, like the other World modules.
var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()



## Everything an evolution record adds to a unit, summed once.
class Bonus:
	var stats := GameData.StatBlock.new()
	var abilities: Array[String] = []
	var tags: Array[String] = []
	## Damage type (or "dot") -> percent taken.
	var resist: Dictionary = {}
	var element: String = ""
	var combo: GameData.ComboDef = null
	var sets: Array[GameData.SetBonusDef] = []


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


# --- Queries (client, tests and the tree read these) ---

func record_of(e: Entity) -> EvoRecord:
	return e.evolution if e != null else null


func bonus_of(e: Entity) -> Bonus:
	if e == null or e.evolution == null:
		return null
	# Cached on the record: a finished step always makes a fresh record, so
	# the cache never goes stale.
	if e.evolution.cached_bonus == null:
		e.evolution.cached_bonus = _build_bonus(e.evolution, e.type_id, e.owner)
	return e.evolution.cached_bonus


## The unit's element for the element matrix ("" = none).
func element_of(e: Entity) -> String:
	var b := bonus_of(e)
	return b.element if b != null else ""


func combo_of(e: Entity) -> GameData.ComboDef:
	var b := bonus_of(e)
	return b.combo if b != null else null


## "Molten Bullet Ant", "Fire Soldier", "Elite Water Major"; the plain name
## for units that never evolved.
func display_name(e: Entity) -> String:
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	var b := bonus_of(e)
	if b == null:
		return ud.name
	var parts: Array[String] = []
	var form := ""
	for s in b.sets:
		if not s.form.is_empty():
			form = s.form
	if not form.is_empty() and not ud.has_tag(GameData.TAG_SUPER):
		parts.append(form)
	if b.combo != null:
		parts.append(b.combo.name)
	elif not b.element.is_empty():
		parts.append((world.data.aspects[b.element] as GameData.AspectDef).adjective)
	parts.append(ud.name)
	return " ".join(parts)


## Mutation buildings this unit's faction/species can visit, and how many it has.
func progress(e: Entity) -> Dictionary:
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	var all: Array[String] = world.data.evolution_buildings(ud.faction, world.species_of(e.owner))
	var visited: Array[String] = []
	if e.evolution != null:
		for b in e.evolution.visited:
			if all.has(b):
				visited.append(b)
	var missing: Array[String] = []
	for b in all:
		if not visited.has(b):
			missing.append(b)
	return {"visited": visited, "total": all.size(), "missing": missing}


## Why `e` cannot ascend into `f` yet ("" = it can, cap aside).
func ascend_error(e: Entity, f: GameData.SuperFormDef) -> String:
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	if ud.faction != f.faction:
		return "Wrong faction"
	if ud.has_tag(GameData.TAG_SUPER):
		return "Already a super form"
	var p := progress(e)
	if f.all_buildings and (p["missing"] as Array).size() > 0:
		return "Visit every mutation building (%d/%d)" % [(p["visited"] as Array).size(), p["total"]]
	for a in f.aspects:
		if e.evolution == null or e.evolution.aspects.get(a, 0) <= 0:
			return "Needs the %s aspect" % (world.data.aspects[a] as GameData.AspectDef).name
	return ""


## Super units of `f` a player has (alive, or ascending inside a building).
func super_count(player: int, f: GameData.SuperFormDef) -> int:
	var kinds := f.units()
	var n := 0
	for e: Entity in world.entities():
		if e.owner != player or not e.is_unit():
			continue
		if kinds.has(e.type_id) or (e.mutating and kinds.has(e.mutation_to)):
			n += 1
	return n


## The super unit `e` would become: the first variant whose dominant aspect
## and last building match, else the default.
func super_variant(e: Entity, f: GameData.SuperFormDef) -> String:
	var dom := e.evolution.dominant() if e.evolution != null else ""
	var last := e.evolution.last_building if e.evolution != null else ""
	for v: Dictionary in f.variants:
		var asp: String = v["aspect"]
		var lb: Array = v["last_building"]
		if (asp.is_empty() or asp == dom) and (lb.is_empty() or lb.has(last)):
			return v["unit"]
	return f.unit


## What an infusion or mutation in `building` would give `e`: new trait ids,
## ranked-up trait ids and the aspect gained. Empty lists = nothing new.
func gain_preview(e: Entity, building: String, extra_traits: Array[String] = [], aspect_pick := "") -> Dictionary:
	var rec: EvoRecord = e.evolution
	var revisit := rec != null and rec.visited.has(building)
	var gained: Array[String] = []
	var ranked: Array[String] = []
	var ids: Array[String] = []
	for t in world.data.traits_of_building(building):
		ids.append(t.id)
	for t in extra_traits:
		if not ids.has(t):
			ids.append(t)
	for tid in ids:
		var t: GameData.TraitDef = world.data.traits[tid]
		var rank := rec.rank_of(tid) if rec != null else 0
		if rank == 0:
			gained.append(tid)
		elif revisit and rank < t.max_rank:
			ranked.append(tid)
	var aspect := ""
	if not revisit:
		aspect = pick_aspect(building, aspect_pick)
	return {"gained": gained, "ranked": ranked, "aspect": aspect}


## The aspect a building gives for a player's pick (the first one when the
## pick is not offered there; "" when it offers none).
func pick_aspect(building: String, pick: String) -> String:
	var offered: Array[String] = world.data.aspects_of_building(building)
	if offered.is_empty():
		return ""
	return pick if offered.has(pick) else offered[0]


# --- Changes (the World calls these when a step finishes) ---

## The record the unit coming out of `m` in `building` carries: the old one,
## plus the visit, its traits and aspect.
func next_record(old: EvoRecord, m: GameData.MutationDef, building: String, aspect_pick: String) -> EvoRecord:
	var rec: EvoRecord = old.copy() if old != null else EvoRecord.new()
	var revisit := rec.visited.has(building)
	var ids: Array[String] = []
	for t in world.data.traits_of_building(building):
		ids.append(t.id)
	for t in m.traits:
		if not ids.has(t):
			ids.append(t)
	for tid in ids:
		var t: GameData.TraitDef = world.data.traits[tid]
		var rank := rec.rank_of(tid)
		if rank == 0:
			rec.traits[tid] = 1
		elif revisit and rank < t.max_rank:
			rec.traits[tid] = rank + 1
	if not revisit:
		rec.visited.append(building)
		var a := pick_aspect(building, aspect_pick)
		if not a.is_empty():
			rec.aspects[a] = int(rec.aspects.get(a, 0)) + 1
			rec.last_aspect = a
	rec.last_building = building
	rec.path.append(m.id)
	return rec


func _build_bonus(rec: EvoRecord, type_id: String, owner: int) -> Bonus:
	var data: GameData = world.data
	var b := Bonus.new()
	for tid in rec.trait_ids():
		var t: GameData.TraitDef = data.traits.get(tid)
		if t == null:
			continue
		b.stats.add(t.stats, rec.traits[tid])
		_add_all(b.abilities, t.abilities)
		_add_all(b.tags, t.tags)
	for aid in rec.aspect_ids():
		var a: GameData.AspectDef = data.aspects.get(aid)
		if a == null:
			continue
		b.stats.add(a.stats, rec.aspects[aid])
		# Only the dominant element's abilities: a hybrid trades a second
		# toolkit for softer matchups (combo "takes"), not both at once.
		if aid == rec.dominant():
			_add_all(b.abilities, a.abilities)
		for k: String in a.resist:
			b.resist[k] = int(b.resist.get(k, 100)) * int(a.resist[k]) / 100
	b.element = rec.dominant()
	var sec := rec.secondary()
	if not sec.is_empty():
		var pair: Array[String] = [b.element, sec]
		pair.sort()
		var keys := data.combos.keys()
		keys.sort()
		for k: String in keys:
			var c: GameData.ComboDef = data.combos[k]
			if c.aspects == pair:
				b.combo = c
				b.stats.add(c.stats)
				_add_all(b.abilities, c.abilities)
				break
	var ud: GameData.UnitDef = data.units[type_id]
	var species: String = world.species_of(owner)
	var sk := data.set_bonuses.keys()
	sk.sort()
	var sets: Array[GameData.SetBonusDef] = []
	for k: String in sk:
		var s: GameData.SetBonusDef = data.set_bonuses[k]
		if s.faction == ud.faction and (s.species.is_empty() or s.species.has(species)) \
				and rec.distinct() >= s.distinct:
			sets.append(s)
	sets.sort_custom(func(x: GameData.SetBonusDef, y: GameData.SetBonusDef) -> bool:
		return x.distinct < y.distinct or (x.distinct == y.distinct and x.id < y.id))
	for s in sets:
		b.stats.add(s.stats)
		_add_all(b.abilities, s.abilities)
	b.sets = sets
	return b


static func _add_all(into: Array[String], ids: Array[String]) -> void:
	for id in ids:
		if not into.has(id):
			into.append(id)
