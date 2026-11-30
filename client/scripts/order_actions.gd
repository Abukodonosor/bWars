## Orders added on top of game_actions.gd: force attack, follow, cancelling
## (construction, upgrade, one production slot) and demolish. Each is one
## function reached by its card button, its hotkey and its mouse shortcut
## alike. The sim side is Agent BC's (Command.attack(..., force),
## Command.follow, Command.cancel_train, Command.demolish): every call asks
## sim_contract.gd first and says so when the sim lacks it, so the client
## runs before and after BC's merge. Names: docs/UI_CONTRACTS.md.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Orders = preload("res://scripts/orders.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const SimContract = preload("res://scripts/sim_contract.gd")

## The production queue length when neither Rules.max_queue nor
## World.MAX_PRODUCTION is there.
const QUEUE_FALLBACK := 5

## The match (game.gd).
var g: Node
## Client-side follow links (unit -> target) for the follow line, used when
## the sim has no FOLLOW order to read back.
var follows := {}


func _init(game: Node) -> void:
	g = game


func _stamp() -> void:
	g._mode_frame = Engine.get_process_frames()


# --- Modes ---------------------------------------------------------------

## Force attack (button, Ctrl+A): the next click attacks whatever it hits,
## own units and buildings included.
func enter_force_attack() -> void:
	g._cancel_targeting()
	g.input_mode.enter(InputMode.Mode.ATTACK_MOVE, "force", "Force attack")
	_stamp()
	g.hud.set_targeting("Force attack: left-click any unit or building, yours too   (right-click or Esc cancels)")


## Follow (button, F): the next click picks the unit to follow.
func enter_follow_pick() -> void:
	g._cancel_targeting()
	g.input_mode.enter(InputMode.Mode.FOLLOW_PICK)
	_stamp()
	g.hud.set_targeting("Follow: left-click a unit to follow   (right-click or Esc cancels)")


# --- Orders --------------------------------------------------------------

static func force_command(world: World, player: int, ids: Array[int], target: Entity, shift: bool) -> Variant:
	var attackers: Array[int] = []
	for id in Orders.own_units(world, player, ids):
		if id != target.id and world.data.units[world.get_entity(id).type_id].attack_damage > 0:
			attackers.append(id)
	if attackers.is_empty():
		return null
	if SimContract.has_func("force_attack"):
		return SimContract.command("force_attack", [world.tick, player, attackers, target.id, shift])
	if SimContract.arg_count("attack") >= 6:
		return SimContract.command("attack", [world.tick, player, attackers, target.id, shift, true])
	return null


## Attack `target` even if it is friendly. False when nothing could be sent.
func force_attack(target: Entity, shift := false) -> bool:
	if target == null:
		return false
	var c: Variant = force_command(g.world, g.LOCAL_PLAYER, g.selection.ids, target, shift)
	if c == null:
		g.hud.show_error("Force attack is not in this build's rules yet" if not supported() else "No unit can attack that")
		return false
	g.game_orders._issue([c] as Array[Command], g.game_picking._ground_under(target), target)
	return true


static func supported() -> bool:
	return SimContract.has_func("force_attack") or SimContract.arg_count("attack") >= 6


static func follow_command(world: World, player: int, ids: Array[int], target: Entity, shift: bool) -> Variant:
	var units := Orders.own_units(world, player, ids).filter(func(id: int) -> bool: return id != target.id)
	if units.is_empty():
		return null
	var typed: Array[int] = []
	typed.assign(units)
	if SimContract.has_func("follow"):
		return SimContract.command("follow", [world.tick, player, typed, target.id, shift])
	# Older sim: a move onto the target's spot (no re-pathing as it walks).
	return Command.move(world.tick, player, typed, target.position, shift)


## Follow `target` (a unit). False for anything else.
func follow(target: Entity, shift := false) -> bool:
	if target == null or not target.is_unit():
		g.hud.show_error("Must target a unit")
		return false
	var c: Variant = follow_command(g.world, g.LOCAL_PLAYER, g.selection.ids, target, shift)
	if c == null:
		return false
	g.game_orders._issue([c] as Array[Command], null, target)
	for id: int in (c as Command).unit_ids:
		follows[id] = target.id
	return true


## Forget client follow links of units that just got another order
## (follow() sets them again right after its own order).
func on_issued(cmds: Array) -> void:
	for c: Command in cmds:
		for id in c.unit_ids:
			follows.erase(id)


# --- Cancel and demolish --------------------------------------------------

## Production queue length: Rules.max_queue (BC), else World.MAX_PRODUCTION.
static func max_queue(world: World) -> int:
	if world.rules != null and "max_queue" in world.rules:
		return int(world.rules.max_queue)
	return int((World as Script).get_script_constant_map().get("MAX_PRODUCTION", QUEUE_FALLBACK))


## Refund for cancelling construction / an upgrade: cost * cancel_refund %.
static func build_refund(world: World, b: Entity) -> Dictionary:
	var d: GameData.BuildingDef = world.data.buildings[b.type_id]
	var out := {}
	for k: String in d.cost:
		out[k] = int(d.cost[k]) * d.cancel_refund / 100
	return out


## True when cancelling this site can cost the worker (a race whose worker
## turns into the building: data "consumes_builder", BC's rules).
static func worker_at_risk(world: World, b: Entity) -> bool:
	var d: GameData.BuildingDef = world.data.buildings[b.type_id]
	return b.constructing and "consumes_builder" in d and bool(d.get("consumes_builder"))


func cancel_construction(b: Entity) -> void:
	if b != null and b.constructing:
		g.game_orders._issue([Command.cancel_build(g.world.tick, g.LOCAL_PLAYER, b.id)] as Array[Command])


static func can_cancel_slot() -> bool:
	return SimContract.has_func("cancel_train")


## Cancel production slot `index` (0 = the one in progress) of `b`.
func cancel_slot(b: Entity, index: int) -> void:
	if b == null or index < 0 or index >= b.production.size():
		return
	var c: Variant = SimContract.command("cancel_train", [g.world.tick, g.LOCAL_PLAYER, b.id, index])
	if c == null:
		g.hud.show_error("Cancelling training is not in this build's rules yet")
		return
	g.game_orders._issue([c] as Array[Command])


static func can_demolish() -> bool:
	return SimContract.has_func("demolish")


func demolish(b: Entity) -> void:
	var c: Variant = SimContract.command("demolish", [g.world.tick, g.LOCAL_PLAYER, b.id]) if b != null else null
	if c != null:
		g.game_orders._issue([c] as Array[Command])


## Train with the click's modifiers: 1, Shift 5, Ctrl+Shift up to the cap.
func train_many(unit_id: String) -> void:
	var n := 1
	if Input.is_key_pressed(KEY_SHIFT):
		n = 5
		if Input.is_key_pressed(KEY_CTRL):
			n = max_queue(g.world)
	# Spread over the selected buildings, shortest queue first (the sim only
	# sees the queues grow next tick, so count here).
	var queued := {}
	for id in g.selection.active_ids():
		var b: Entity = g.world.get_entity(id)
		if b != null and b.kind == Entity.Kind.BUILDING and b.owner == g.LOCAL_PLAYER and not b.constructing \
				and g.world.data.buildings[b.type_id].produces.has(unit_id):
			queued[b.id] = b.production.size()
	var cap := max_queue(g.world)
	for i in n:
		var best := -1
		for id: int in queued:
			if queued[id] < cap and (best < 0 or queued[id] < queued[best]):
				best = id
		if best < 0:
			if i == 0:
				g.hud.show_error("Production queue is full")
			return
		queued[best] += 1
		g._issue([Command.train(g.world.tick, g.LOCAL_PLAYER, best, unit_id)] as Array[Command])
