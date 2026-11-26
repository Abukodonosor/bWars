## Command-layer fuzz: random valid and invalid commands (wrong owner, dead
## and made-up ids, duplicate and huge id lists, off-map and int32-extreme
## points, unknown types, bad building / mutation / ability ids, cancels of
## other players' sites) must be rejected or applied without a script error,
## without breaking invariants, and identically on two runs (no desync).
## Fixed seeds keep failures reproducible: FUZZ_SEEDS lists them.
## Regression tests for the envelope checks in World._apply come first.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Invariants = preload("sim_invariants.gd")

const FUZZ_SEEDS: Array[int] = [11, 23, 37, 41, 59]
const FUZZ_TICKS := 360
## Fixture world bounds: both bases (x 0 and 60) plus margin.
const BOUNDS := Rect2i(-40000, -40000, 140000, 90000)

const BUILDINGS: Array[String] = ["ant_fungus_garden", "chitin_forge", "ant_hive", "ant_tunnel_mouth", "no_such_building", ""]
const UNITS: Array[String] = ["ant_worker", "ant_soldier", "ant_flyer", "giant_squid", ""]
const MUTATIONS: Array[String] = ["", "mut_ant_worker_to_soldier", "ant_worker_to_soldier", "nope"]
const ABILITIES: Array[String] = ["", "no_such_ability", "ant_soldier_charge"]


func _world(seed_value: int) -> World:
	var w := H.make_world(seed_value)
	w.map_bounds = BOUNDS
	return w


func _rejections(w: World) -> Array[String]:
	var out: Array[String] = []
	for ev in w.events:
		if ev["type"] == "rejected":
			out.append(str(ev["reason"]))
	return out


# --- Regressions for the envelope checks ---

func test_neutral_player_cannot_command_creeps() -> void:
	var w := _world(1)
	var creep := w.spawn_unit("ant_soldier", -1, H.at(30, 20))
	w.issue(Command.move(0, -1, [creep.id] as Array[int], H.at(30, -20)))
	w.step()
	check(_rejections(w).has("unknown player"), "player -1 is rejected: %s" % [_rejections(w)])
	check(creep.order != Entity.Order.MOVE, "the creep took no move order")


func test_out_of_range_player_does_not_touch_other_banks() -> void:
	var w := _world(1)
	var hive := H.first_id(w, 1, "ant_hive")
	w.add_resources(1, {"food": 500, "minerals": 500})
	var bank: Dictionary = w.players[1].duplicate()
	for p: int in [-1, 2, 99, -99]:
		w.issue(Command.train(0, p, hive, "ant_worker"))
	w.step()
	check_eq(_rejections(w).count("unknown player"), 4, "every bad player is rejected")
	check_eq(w.players[1], bank, "player 1 paid nothing")


func test_duplicate_ids_give_one_order() -> void:
	var w := _world(1)
	var worker := H.ids_of(w, 0, "ant_worker")[0]
	var ids: Array[int] = [worker, worker, worker]
	w.issue(Command.move(0, 0, ids, H.at(5, 20), true))
	w.issue(Command.move(0, 0, ids, H.at(6, 20), true))
	w.step()
	# Without the dedupe: 1 started + 2 queued, then 3 more queued.
	check_eq(w.get_entity(worker).queue.size(), 1, "one queued move per command, not one per repeated id")


func test_huge_id_list_is_rejected_once() -> void:
	var w := _world(1)
	var ids: Array[int] = []
	for i in World.MAX_COMMAND_UNITS + 1:
		ids.append(i)
	w.issue(Command.move(0, 0, ids, H.at(1, 1)))
	w.step()
	check_eq(_rejections(w), ["too many units in one command"] as Array[String], "one rejection, no per-id flood")


func test_unknown_command_type_is_rejected_without_error() -> void:
	var w := _world(1)
	var c = Command.stop(0, 0, H.ids_of(w, 0, "ant_worker"))
	c.set("type", 999)
	w.issue(c)
	w.issue(null)
	w.step()
	check(_rejections(w).has("unknown command"), "type 999 rejected: %s" % [_rejections(w)])
	check(c.describe().begins_with("TYPE_999"), "describe() survives a bad type: %s" % c.describe())


func test_off_map_move_is_clamped_to_the_map() -> void:
	var w := _world(1)
	var worker := H.ids_of(w, 0, "ant_worker")[0]
	w.issue(Command.move(0, 0, [worker] as Array[int], Vector2i(2147483647, -2147483648)))
	w.step()
	var u := w.get_entity(worker)
	check(BOUNDS.has_point(u.target_pos), "target clamped into the map (%s)" % u.target_pos)
	w.run(400)
	check(BOUNDS.has_point(u.position), "worker stays on the map (%s)" % u.position)


func test_group_move_off_map_keeps_every_slot_on_the_map() -> void:
	var w := _world(1)
	var ids := H.ids_of(w, 0, "ant_worker")
	w.issue(Command.move(0, 0, ids, Vector2i(-2147483648, 2147483647)))
	w.step()
	for id in ids:
		check(BOUNDS.has_point(w.get_entity(id).target_pos), "formation slot of %d on the map (%s)" % [id, w.get_entity(id).target_pos])


func test_bad_and_off_map_rally_points() -> void:
	var w := _world(1)
	var hive := H.first_id(w, 0, "ant_hive")
	var pts: Array[Dictionary] = [{"pos": "nowhere"}, {"pos": Vector2i(-2147483648, 2147483647)}]
	w.issue(Command.set_rally(0, 0, [hive] as Array[int], pts))
	w.step()
	check(_rejections(w).has("bad rally point"), "a non-point rally is rejected: %s" % [_rejections(w)])
	var q: Array = w.get_entity(hive).rally_queue
	check(q.size() == 1 and BOUNDS.has_point(q[0].target_pos), "the off-map rally is clamped onto the map (%s)" % [
		q.map(func(o) -> Vector2i: return o.target_pos)])


# --- Seeded fuzz ---

func test_fuzz_commands_keep_invariants_and_determinism() -> void:
	for s in FUZZ_SEEDS:
		var a := _fuzz_run(s)
		var b := _fuzz_run(s)
		check(a["violations"].is_empty(), "seed %d: invariants hold: %s" % [s, a["violations"].slice(0, 5)])
		check(a["rejected"] > 0, "seed %d: bad commands were rejected (%d)" % [s, a["rejected"]])
		check_eq(b["hash"], a["hash"], "seed %d: same seed, same hash (no desync)" % s)


func _fuzz_run(seed_value: int) -> Dictionary:
	var w := _world(seed_value)
	for p in 2:
		w.add_resources(p, {"food": 400, "minerals": 400})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var inv := Invariants.new(w)
	var rejected := 0
	for t in FUZZ_TICKS:
		for k in rng.randi_range(0, 3):
			w.issue(_random_command(w, rng))
		w.step()
		rejected += _rejections(w).size()
		inv.check_tick()
	return {"hash": w.state_hash(), "violations": inv.violations, "rejected": rejected}


func _random_id(w: World, rng: RandomNumberGenerator) -> int:
	match rng.randi_range(0, 5):
		0:
			return -rng.randi_range(1, 1000)
		1:
			return rng.randi_range(0, 1 << 30)
		2:
			# Ids that existed once (dead or removed) and ones not issued yet.
			return rng.randi_range(0, w._next_id + 5)
	var all := w.entities()
	return all[rng.randi_range(0, all.size() - 1)].id if not all.is_empty() else 1


func _random_ids(w: World, rng: RandomNumberGenerator) -> Array[int]:
	var out: Array[int] = []
	var n := rng.randi_range(0, 4)
	if rng.randf() < 0.02:
		n = rng.randi_range(World.MAX_COMMAND_UNITS - 2, World.MAX_COMMAND_UNITS + 40)
	for i in n:
		out.append(_random_id(w, rng))
	if not out.is_empty() and rng.randf() < 0.2:
		out.append(out[0])
	return out


func _random_pos(rng: RandomNumberGenerator) -> Vector2i:
	if rng.randf() < 0.1:
		return Vector2i(rng.randi_range(-2147483648, 2147483647), rng.randi_range(-2147483648, 2147483647))
	return Vector2i(rng.randi_range(-60000, 160000), rng.randi_range(-60000, 60000))


func _pick(rng: RandomNumberGenerator, list: Array[String]) -> String:
	return list[rng.randi_range(0, list.size() - 1)]


func _random_command(w: World, rng: RandomNumberGenerator):
	var tick := w.tick + rng.randi_range(-2, 2)
	var player := rng.randi_range(0, 1) if rng.randf() < 0.8 else rng.randi_range(-3, 4)
	var ids := _random_ids(w, rng)
	var shift := rng.randf() < 0.3
	var c
	match rng.randi_range(0, 25):
		0: c = Command.move(tick, player, ids, _random_pos(rng), shift, rng.randf() < 0.5)
		1: c = Command.attack_move(tick, player, ids, _random_pos(rng), shift)
		2: c = Command.attack(tick, player, ids, _random_id(w, rng), shift)
		3: c = Command.gather(tick, player, ids, _random_id(w, rng), shift)
		4: c = Command.build(tick, player, _random_id(w, rng), _pick(rng, BUILDINGS), _random_pos(rng), shift)
		5: c = Command.build_resume(tick, player, _random_id(w, rng), _random_id(w, rng), shift)
		6: c = Command.build_group(tick, player, ids, _pick(rng, BUILDINGS), _random_pos(rng), shift)
		7: c = Command.join_build(tick, player, ids, _random_id(w, rng), shift)
		8: c = Command.cancel_build(tick, player, _random_id(w, rng))
		9: c = Command.train(tick, player, _random_id(w, rng), _pick(rng, UNITS))
		10: c = Command.burrow(tick, player, ids, rng.randf() < 0.5)
		11: c = Command.enter_tunnel(tick, player, ids, _random_id(w, rng), shift)
		12: c = Command.link_tunnel(tick, player, _random_id(w, rng), _random_id(w, rng))
		13: c = Command.collapse_tunnel(tick, player, _random_id(w, rng))
		14: c = Command.cast(tick, player, ids, _pick(rng, ABILITIES), _random_id(w, rng), _random_pos(rng), shift)
		15: c = Command.learn(tick, player, _random_id(w, rng), _pick(rng, ABILITIES))
		16: c = Command.autocast(tick, player, ids, _pick(rng, ABILITIES), rng.randf() < 0.5)
		17: c = Command.revive(tick, player, _random_id(w, rng), _pick(rng, UNITS))
		18: c = Command.patrol(tick, player, ids, _random_pos(rng), shift)
		19: c = Command.stop(tick, player, ids)
		20: c = Command.hold(tick, player, ids, shift)
		21: c = Command.mutate(tick, player, _random_id(w, rng), _random_id(w, rng), _pick(rng, MUTATIONS), shift)
		22:
			var pts: Array[Dictionary] = []
			for i in rng.randi_range(0, 20):
				var pt := {"kind": ["move", "gather", "follow", "attack_move", "bogus", 7][rng.randi_range(0, 5)]}
				if rng.randf() < 0.8:
					pt["pos"] = _random_pos(rng) if rng.randf() < 0.8 else "x"
				if rng.randf() < 0.5:
					pt["target_id"] = _random_id(w, rng)
				pts.append(pt)
			c = Command.set_rally(tick, player, ids, pts, shift)
		23: c = Command.clear_rally(tick, player, ids)
		24: c = Command.cancel_mutation(tick, player, ids)
		_:
			c = Command.stop(tick, player, ids)
			c.set("type", rng.randi_range(-5, 60))
	return c
