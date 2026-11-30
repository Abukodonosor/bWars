## Force attack, follow, cancel and the queue cap (order_actions.gd), and the
## card / mode / cursor wiring that goes with them.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const OrderActions = preload("res://scripts/order_actions.gd")
const SimContract = preload("res://scripts/sim_contract.gd")
const Hotkeys = preload("res://scripts/ui/hotkeys.gd")
const InputMode = preload("res://scripts/ui/input_mode.gd")
const HoverInfo = preload("res://scripts/hover_info.gd")


func test_force_attack_follows_the_sim_contract() -> void:
	var w := H.make_world(1)
	var soldier: Entity = w.spawn_unit("ant_soldier", 0, H.at(2, 2))
	var worker: Entity = w.get_entity(H.first_id(w, 0, "ant_worker"))
	var c: Variant = OrderActions.force_command(w, 0, [soldier.id] as Array[int], worker, false)
	if OrderActions.supported():
		check(c != null and (c as Command).target_id == worker.id, "force attack on an own worker")
	else:
		check(c == null, "no force attack before the sim has it")
	check(OrderActions.force_command(w, 0, [worker.id] as Array[int], worker, false) == null, "never on itself")


func test_follow_targets_a_unit() -> void:
	var w := H.make_world(1)
	var ws := H.ids_of(w, 0, "ant_worker")
	var leader: Entity = w.get_entity(ws[0])
	var c: Command = OrderActions.follow_command(w, 0, ws, leader, false)
	check(c != null, "a follow order")
	check(not c.unit_ids.has(leader.id), "the leader does not follow itself")
	if not SimContract.has_func("follow"):
		check_eq(c.type, Command.Type.MOVE, "older sim: a move onto the leader")


func test_queue_cap_and_refunds() -> void:
	var w := H.make_world(1)
	check(OrderActions.max_queue(w) >= 5, "queue cap from the rules / World")
	var hive: Entity = null
	for e: Entity in w.entities():
		if e.owner == 0 and e.kind == Entity.Kind.BUILDING:
			hive = e
			break
	var d = w.data.buildings[hive.type_id]
	var refund := OrderActions.build_refund(w, hive)
	for k: String in d.cost:
		check_eq(refund[k], int(d.cost[k]) * d.cancel_refund / 100, "refund %s" % k)
	check(not OrderActions.worker_at_risk(w, hive), "a finished building risks no worker")


func test_card_keys_mode_and_cursor() -> void:
	check_eq(Hotkeys.ORDERS["follow"], [10, "F"], "Follow on F")
	check_eq(Hotkeys.ORDERS["force_attack"][0], 11, "Force attack slot")
	var used := {}
	for a: String in Hotkeys.ORDERS:
		var slot_key := "%d" % Hotkeys.ORDERS[a][0]
		if a in ["burrow", "unburrow", "mutate_page"]:
			continue
		check(not used.has(slot_key), "slot %s used once (%s)" % [slot_key, a])
		used[slot_key] = true
	check_eq(InputMode.TARGETING[InputMode.Mode.FOLLOW_PICK], "follow", "follow mode name")
	var C := HoverInfo.Cursor
	check_eq(HoverInfo.cursor_for(HoverInfo.Kind.FRIENDLY, true, false, true, false, "attack", false, false),
		C.FORCE_ATTACK, "A over own: force attack cursor")
	check_eq(HoverInfo.cursor_for(HoverInfo.Kind.FRIENDLY, true, false, true, false, "follow", false, false),
		C.FOLLOW, "follow cursor")
