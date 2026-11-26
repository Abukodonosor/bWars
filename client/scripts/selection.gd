## Selection and control groups, WC3/SC2 rules, with no Node dependencies so
## it can be unit-tested headless. Input code decides *which* entities were
## clicked or boxed; this decides what that means for the selection.
##
## Rules:
## - Click selects one entity of any owner (enemy and neutral are inspect-only).
## - Shift+click toggles an own unit in/out of an own-unit selection.
## - Box selects own units; only if the box holds none, own buildings.
## - Shift+box adds to an own-unit selection.
## - Double-click / ctrl+click selects own units (or own buildings) of the
##   clicked type on screen.
## - Ctrl+N stores, Shift+N adds to, N recalls a control group.
## - Units that mutate keep their slot: the new unit replaces the old id.
## - Tab cycles the active subgroup (one type at a time) for the portrait and
##   type-specific buttons, as in SC2; shared orders still go to everyone.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")

signal changed

## Read-only here: selection never changes sim state.
var world: World
var local_player: int
## Selected ids in selection order; the first is the "primary" for the portrait.
var ids: Array[int] = []
## Group number -> Array[int].
var groups: Dictionary = {}
## Index into subgroup_types(); reset whenever the selection changes.
var active_subgroup := 0


func _init(sim_world: World, player: int) -> void:
	world = sim_world
	local_player = player


func is_empty() -> bool:
	return ids.is_empty()


func has(id: int) -> bool:
	return ids.has(id)


func primary_id() -> int:
	return ids[0] if not ids.is_empty() else -1


## True when the selection is own units that can take orders.
func is_commandable() -> bool:
	for id in ids:
		var e: Entity = world.get_entity(id)
		if e != null and e.is_unit() and e.owner == local_player:
			return true
	return false


func clear() -> void:
	if ids.is_empty():
		return
	ids.clear()
	changed.emit()


func click(e: Entity, additive: bool) -> void:
	if e == null:
		if not additive:
			clear()
		return
	if additive and _own_unit(e) and _all_own_units_in_current():
		if ids.has(e.id):
			ids.erase(e.id)
		else:
			ids.append(e.id)
		changed.emit()
		return
	_replace_ids([e.id])


func box(candidates: Array[Entity], additive: bool) -> void:
	var picked: Array[int] = []
	for e in candidates:
		if _own_unit(e) and not e.hidden:
			picked.append(e.id)
	if picked.is_empty() and not additive:
		for e in candidates:
			if e.kind == Entity.Kind.BUILDING and e.owner == local_player:
				picked.append(e.id)
	if additive:
		if not _all_own_units_in_current():
			ids.clear()
		for id in picked:
			if not ids.has(id):
				ids.append(id)
		changed.emit()
	elif not picked.is_empty():
		_replace_ids(picked)
	else:
		clear()


## `on_screen` are the entities currently visible; only own units of
## `clicked`'s type among them are selected.
func select_same_type(clicked: Entity, on_screen: Array[Entity], additive: bool) -> void:
	if clicked != null and clicked.kind == Entity.Kind.BUILDING and clicked.owner == local_player:
		var same: Array[int] = []
		for e in on_screen:
			if e.kind == Entity.Kind.BUILDING and e.owner == local_player and e.type_id == clicked.type_id \
					and e.constructing == clicked.constructing:
				same.append(e.id)
		_replace_ids(same if not same.is_empty() else [clicked.id] as Array[int])
		return
	if clicked == null or not _own_unit(clicked):
		click(clicked, additive)
		return
	var picked: Array[int] = []
	if additive and _all_own_units_in_current():
		picked = ids.duplicate()
	for e in on_screen:
		if _own_unit(e) and not e.hidden and e.type_id == clicked.type_id and not picked.has(e.id):
			picked.append(e.id)
	_replace_ids(picked)


func assign_group(n: int) -> void:
	groups[n] = ids.duplicate()


func add_to_group(n: int) -> void:
	var g: Array[int] = []
	g.assign(groups.get(n, []))
	for id in ids:
		if not g.has(id):
			g.append(id)
	groups[n] = g
	_replace_ids(g)


## Returns false (selection unchanged) when the group is empty.
func recall_group(n: int) -> bool:
	var g: Array[int] = []
	for id: int in groups.get(n, []):
		var e: Entity = world.get_entity(id)
		if e != null and not e.hidden:
			g.append(id)
	if g.is_empty():
		return false
	_replace_ids(g)
	return true


## A unit finished mutating: the new unit takes the old one's place in the
## selection and every group, as morphs do in SC2.
func replace_id(old_id: int, new_id: int) -> void:
	var touched := false
	for n: int in groups:
		var g: Array = groups[n]
		var i := g.find(old_id)
		if i >= 0:
			g[i] = new_id
	var j := ids.find(old_id)
	if j >= 0:
		ids[j] = new_id
		touched = true
	if touched:
		changed.emit()


## Drops dead and hidden ids from the selection, and dead ids from groups.
## Hidden (mutating) units stay in groups so replace_id can swap them later.
func prune() -> void:
	var kept: Array[int] = []
	for id in ids:
		var e: Entity = world.get_entity(id)
		# Enemies that slip into the fog drop out of the selection (WC3).
		if e != null and not e.hidden and world.can_see(local_player, e):
			kept.append(id)
	for n: int in groups:
		var g: Array[int] = []
		for id: int in groups[n]:
			if world.get_entity(id) != null:
				g.append(id)
		groups[n] = g
	if kept.size() != ids.size():
		ids = kept
		active_subgroup = mini(active_subgroup, maxi(subgroup_types().size() - 1, 0))
		changed.emit()


func _replace_ids(new_ids: Array[int]) -> void:
	if new_ids == ids:
		return
	ids = new_ids.duplicate()
	active_subgroup = 0
	changed.emit()


## Distinct types in the selection: heroes, other units, then buildings, each by type id,
## so the order is stable no matter how the selection was built.
func subgroup_types() -> Array[String]:
	var units: Array[String] = []
	var others: Array[String] = []
	for id in ids:
		var e: Entity = world.get_entity(id)
		if e == null:
			continue
		var bucket := units if e.is_unit() else others
		if not bucket.has(e.type_id):
			bucket.append(e.type_id)
	units.sort()
	others.sort()
	# Heroes lead (WC3): their abilities are on Q W E R right after selecting.
	var heroes: Array[String] = units.filter(func(t: String) -> bool: return world.data.heroes.has(t))
	var rest: Array[String] = units.filter(func(t: String) -> bool: return not world.data.heroes.has(t))
	return heroes + rest + others


func active_type() -> String:
	var types := subgroup_types()
	return types[active_subgroup % types.size()] if not types.is_empty() else ""


## Ids of the active subgroup, in selection order.
func active_ids() -> Array[int]:
	var t := active_type()
	var out: Array[int] = []
	for id in ids:
		var e: Entity = world.get_entity(id)
		if e != null and e.type_id == t:
			out.append(id)
	return out


func cycle_subgroup(backwards: bool = false) -> void:
	var n := subgroup_types().size()
	if n < 2:
		return
	active_subgroup = posmod(active_subgroup + (-1 if backwards else 1), n)
	changed.emit()


func _own_unit(e: Entity) -> bool:
	return e.is_unit() and e.owner == local_player


## Shift-click/box may only grow a selection of own units, never mix them with
## a building or an inspected enemy. Empty counts as own units.
func _all_own_units_in_current() -> bool:
	for id in ids:
		var e: Entity = world.get_entity(id)
		if e == null or not _own_unit(e):
			return false
	return true
