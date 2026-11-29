## Bot command layer: every command is checked against the sim's own rules
## before it is sent, so the sim never rejects one. Extends the ledger;
## bot.gd extends this.
extends "bot_ledger.gd"

const Command = preload("../command.gd")


# --- Commands (every one is checked first, so the sim never rejects it) ---

func commandable(u: Entity) -> bool:
	return u != null and u.alive and u.owner == player and u.is_unit() and not u.mutating and not u.in_tunnel \
		and not u.burrowed and not u.hidden


func _ids(units: Array) -> Array[int]:
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u):
			ids.append(u.id)
	return ids


func _send(cmd) -> bool:
	if commands_left <= 0:
		return false
	commands_left -= 1
	stats["commands"] += 1
	world.issue(cmd)
	if debug_log.enabled:
		debug_log.add(world.tick, "cmd", cmd.describe())
	return true


func budget() -> int:
	return commands_left


func move(units: Array, pos: Vector2i, pace := false) -> bool:
	var ids := _ids(units)
	return not ids.is_empty() and _send(Command.move(world.tick, player, ids, clamp_pos(pos), false, pace))


func attack_move(units: Array, pos: Vector2i, pace := false) -> bool:
	var ids := _ids(units)
	return not ids.is_empty() and _send(Command.attack_move(world.tick, player, ids, clamp_pos(pos), false, pace))


func attack(units: Array, target: Entity) -> bool:
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u) and world.can_attack(u, target):
			ids.append(u.id)
	return not ids.is_empty() and _send(Command.attack(world.tick, player, ids, target.id))


## Surround (sim/surround.gd): checked with the sim's own order rules.
func surround(units: Array, target: Entity, hold_ring := false) -> bool:
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u) and world.surround.order_error(player, u, target).is_empty():
			ids.append(u.id)
	return not ids.is_empty() and _send(Command.surround(world.tick, player, ids, target.id, false, hold_ring))


func gather(u: Entity, node: Entity) -> bool:
	if not commandable(u) or node == null or not node.alive or node.kind != Entity.Kind.RESOURCE:
		return false
	if not (world.data.units[u.type_id] as GameData.UnitDef).can_gather(node.resource_kind):
		return false
	return _send(Command.gather(world.tick, player, [u.id] as Array[int], node.id))


func hold(units: Array) -> bool:
	var ids := _ids(units)
	return not ids.is_empty() and _send(Command.hold(world.tick, player, ids))


## A crew places and builds `type_id` at `pos`; the money is set aside until
## the first of them lays the site.
func build(units: Array, type_id: String, pos: Vector2i) -> bool:
	var def: GameData.BuildingDef = world.data.buildings.get(type_id)
	if def == null or units.is_empty() or not can_afford(def.cost, true):
		return false
	var ids: Array[int] = []
	for u: Entity in units:
		if commandable(u) and world._build_order_error(u, type_id, pos).is_empty():
			ids.append(u.id)
	if ids.is_empty() or ids.size() > def.workers_max:
		return false
	if not _send(Command.build_group(world.tick, player, ids, type_id, pos)):
		return false
	add_job("build:%d" % ids[0], "build", def.cost, 0, ids, type_id, pos)
	last_action = "Building %s" % def.name
	return true


## Sends workers to an unfinished own site, never more than it has free slots.
func join_build(units: Array, site: Entity) -> bool:
	if site == null or not site.alive or site.owner != player or not site.constructing:
		return false
	var free := site.build_slots.count(-1)
	var ids: Array[int] = []
	for u: Entity in units:
		if ids.size() >= free:
			break
		if commandable(u) and world._can_build(u, site.type_id):
			ids.append(u.id)
	return not ids.is_empty() and _send(Command.join_build(world.tick, player, ids, site.id))


## A unit walks into `building` and mutates (`m`); money and supply are set
## aside until it is inside.
func mutate(u: Entity, building: Entity, m: GameData.MutationDef) -> bool:
	if not commandable(u) or building == null or not building.alive or building.owner != player or building.constructing:
		return false
	if m.from_unit != u.type_id or m.building != building.type_id:
		return false
	if not mutation_error(u, building, m).is_empty():
		return false
	var cost := mutation_cost(u, m)
	var to := mutation_result(u, m)
	var extra: int = (world.data.units[to] as GameData.UnitDef).supply - (world.data.units[u.type_id] as GameData.UnitDef).supply
	if not can_afford(cost) or (extra > 0 and free_supply() < extra):
		return false
	if not _send(Command.mutate(world.tick, player, u.id, building.id, m.id)):
		return false
	add_job("mutate:%d" % u.id, "mutate", cost, maxi(extra, 0), [u.id])
	last_action = "Mutating into %s" % (world.data.units[to] as GameData.UnitDef).name
	return true


## The sim's own reason a mutation would be refused ("" = fine): tier gates,
## experience, evolution rules (sim/mutation_rules.gd when present).
func mutation_error(u: Entity, building: Entity, m: GameData.MutationDef) -> String:
	var mr = world.get("mutation_rules")
	if mr != null and mr.has_method("order_error"):
		return mr.order_error(u, building, m)
	return ""


## What a mutation costs this unit (infusions grow per rank).
func mutation_cost(u: Entity, m: GameData.MutationDef) -> Dictionary:
	var mr = world.get("mutation_rules")
	if mr != null and mr.has_method("cost_for"):
		return mr.cost_for(u, m)
	return m.cost


func mutation_result(u: Entity, m: GameData.MutationDef) -> String:
	var mr = world.get("mutation_rules")
	if mr != null and mr.has_method("result_type"):
		return mr.result_type(u, m)
	return m.to_unit


## Buildings a mutation still needs (tier gates), [] when none or unknown.
func mutation_missing(m: GameData.MutationDef) -> Array[String]:
	if world.has_method("mutation_missing"):
		return world.mutation_missing(player, m)
	return [] as Array[String]


func train(building: Entity, unit_type: String, ignore_soft := false) -> bool:
	if building == null or building.owner != player or building.constructing:
		return false
	var bd: GameData.BuildingDef = world.data.buildings[building.type_id]
	var ud: GameData.UnitDef = world.data.units.get(unit_type)
	if ud == null or not bd.produces.has(unit_type) or building.production.size() >= world.MAX_PRODUCTION:
		return false
	if not can_afford(ud.cost, ignore_soft) or free_supply() < ud.supply:
		return false
	if not world.heroes.summon_error(player, building, unit_type).is_empty():
		return false
	if not _send(Command.train(world.tick, player, building.id, unit_type)):
		return false
	# Paid when the step applies it: hold the money until then so nothing
	# else this tick spends it twice. The snapshot sees the supply next tick.
	_paid_now(ud.cost)
	snap.supply_used += ud.supply
	last_action = "Training %s" % ud.name
	return true


## Casts an ability if the sim would accept it right now.
func cast(u: Entity, ability_id: String, target: Entity = null, pos := Vector2i.ZERO) -> bool:
	if not commandable(u):
		return false
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if a == null or a.toggle:
		return false
	if not world.abilities.cast_error(u, ability_id, target).is_empty():
		return false
	if not can_afford(a.cost, true):
		return false
	var cmd = Command.cast(world.tick, player, [u.id] as Array[int], ability_id,
		target.id if target != null else -1, clamp_pos(pos))
	return _send(cmd)


func learn(hero_e: Entity, ability_id: String) -> bool:
	if not commandable(hero_e) or not world.heroes.learn_error(hero_e, ability_id).is_empty():
		return false
	return _send(Command.learn(world.tick, player, hero_e.id, ability_id))


func set_autocast(u: Entity, ability_id: String, on: bool) -> bool:
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if not commandable(u) or a == null or not a.autocast or not world.abilities.abilities_of(u).has(ability_id):
		return false
	return _send(Command.autocast(world.tick, player, [u.id] as Array[int], ability_id, on))


func revive(altar: Entity, hero_type: String, cost: Dictionary) -> bool:
	if altar == null or altar.owner != player or altar.constructing or not can_afford(cost, true):
		return false
	if not _send(Command.revive(world.tick, player, altar.id, hero_type)):
		return false
	_paid_now(cost)
	return true


## Money a command pays when this tick's step runs (train, revive): held
## until the next reconcile, by which time the bank shows it.
func _paid_now(cost: Dictionary) -> void:
	_paid_seq += 1
	add_job("paid:%d" % _paid_seq, "paid", cost, 0, [])


## Keeps orders inside the map (the sim clamps nothing for us).
func clamp_pos(p: Vector2i) -> Vector2i:
	var b: Rect2i = world.map_bounds
	if b.size.x <= 0 or b.size.x >= 100_000_000:
		return p
	var m := Fixed.SCALE
	return Vector2i(clampi(p.x, b.position.x + m, b.end.x - m), clampi(p.y, b.position.y + m, b.end.y - m))


