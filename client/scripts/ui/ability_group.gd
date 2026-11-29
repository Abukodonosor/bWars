## What the spell strip shows for the active subgroup (ability_bar.gd).
## A hero subgroup shows that hero's own bar. Any other subgroup shows the
## union of the abilities of ALL its units (never only the first few: a big
## army's casters can sit anywhere in it), each with how many casters know it,
## how many are ready now, and the best one (ready, else soonest off cooldown)
## whose cooldown and mana the button draws. In a group, passives and auras
## move to a small icon row so the buttons stay for things to press.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Orders = preload("res://scripts/orders.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")


## {"hero": Entity|null, "abilities": [id], "passives": [id], "rep": {id: Entity},
##  "ready": {id: int}, "total": {id: int}, "hotkeys": {id: String}, "count": int}
static func collect(world: World, player: int, active: Array[int]) -> Dictionary:
	var out := {"hero": null, "abilities": [] as Array[String], "passives": [] as Array[String], "rep": {},
		"ready": {}, "total": {}, "hotkeys": {}, "count": 0}
	var units := Orders.own_units(world, player, active, true)
	out["count"] = units.size()
	for id in units:
		var e := world.get_entity(id)
		if world.data.heroes.has(e.type_id) and not AbilityOrders.bar_abilities(world, e).is_empty():
			out["hero"] = e
			for ab in AbilityOrders.bar_abilities(world, e):
				out["abilities"].append(ab)
				out["rep"][ab] = e
				out["hotkeys"][ab] = AbilityOrders.hotkey_for(world, e, ab)
			return out
	var group := units.size() > 1
	for id in units:
		var e := world.get_entity(id)
		for ab in AbilityOrders.bar_abilities(world, e):
			var a: GameData.AbilityDef = world.data.abilities[ab]
			var passive := a.is_aura() or a.is_passive()
			var list: Array[String] = out["passives"] if group and passive else out["abilities"]
			if not list.has(ab):
				list.append(ab)
				out["total"][ab] = 0
				out["ready"][ab] = 0
			if world.abilities.level_of(e, ab) <= 0:
				continue
			out["total"][ab] += 1
			var ready := world.abilities.ready_error(e, ab).is_empty()
			if ready:
				out["ready"][ab] += 1
			out["rep"][ab] = _better(world, ab, out["rep"].get(ab), e, ready)
	_assign_hotkeys(world, out)
	return out


## Ready beats not ready; then the shorter cooldown left.
static func _better(world: World, ab: String, cur: Entity, e: Entity, e_ready: bool) -> Entity:
	if cur == null:
		return e
	var cur_ready := world.abilities.ready_error(cur, ab).is_empty()
	if cur_ready != e_ready:
		return e if e_ready else cur
	return e if world.abilities.cooldown_left(e, ab) < world.abilities.cooldown_left(cur, ab) else cur


## Data hotkeys first (Healing Spit on E), then the free keys of the
## hotkey order, so two unit types never share one key on the strip.
static func _assign_hotkeys(world: World, out: Dictionary) -> void:
	var used := {}
	var keys: Dictionary = out["hotkeys"]
	for ab: String in out["abilities"]:
		var a: GameData.AbilityDef = world.data.abilities[ab]
		if a.is_aura() or a.is_passive():
			keys[ab] = ""
		elif not a.hotkey.is_empty() and not used.has(a.hotkey):
			keys[ab] = a.hotkey
			used[a.hotkey] = true
	for ab: String in out["abilities"]:
		if keys.has(ab):
			continue
		keys[ab] = ""
		for k: String in AbilityOrders.HOTKEYS:
			if not used.has(k):
				keys[ab] = k
				used[k] = true
				break
