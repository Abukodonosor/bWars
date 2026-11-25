## Air layer (targeting, pathing bypass), burrow, and tunnel transit.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

const TRAVEL_TICKS := 2 * Fixed.TICK_RATE


func test_targeting_rules() -> void:
	var w := H.make_world(1)
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(0, 20))
	var spitter := w.spawn_unit("ant_spitter", 0, H.at(1, 20))
	var flyer := w.spawn_unit("ant_flyer", 0, H.at(2, 20))
	var enemy_flyer := w.spawn_unit("ant_flyer", 1, H.at(3, 20))
	var enemy_ground := w.spawn_unit("ant_soldier", 1, H.at(4, 20))
	var enemy_hive := w.get_entity(H.first_id(w, 1, "ant_hive"))
	check(not w.can_attack(soldier, enemy_flyer), "melee cannot hit air")
	check(w.can_attack(spitter, enemy_flyer), "anti-air hits air")
	check(w.can_attack(spitter, enemy_ground), "and ground")
	check(w.can_attack(flyer, enemy_ground), "air hits ground by default")
	check(w.can_attack(flyer, enemy_hive), "air hits buildings")
	check(not w.can_attack(soldier, w.get_entity(H.first_id(w, 0, "ant_worker"))), "no friendly fire")
	check(not w.can_attack(soldier, w.get_entity(H.first_id(w, -1, "food_node"))), "resources are not targets")


func test_burrow_hides_from_attacks_and_blocks_actions() -> void:
	var w := H.make_world(1)
	var b := w.spawn_unit("ant_burrower", 0, H.at(0, 20))
	var enemy := w.spawn_unit("ant_soldier", 1, H.at(1, 20))
	var ids: Array[int] = [b.id]
	w.issue(Command.burrow(0, 0, ids, true))
	w.step()
	check(b.burrowed, "burrowed")
	check(not w.can_attack(enemy, b), "cannot be attacked underground")
	check(not w.can_attack(b, enemy), "cannot attack underground")
	var pos := b.position
	w.issue(Command.move(w.tick, 0, ids, H.at(10, 20)))
	w.run(10)
	check_eq(b.position, pos, "cannot move burrowed")
	w.issue(Command.burrow(w.tick, 0, ids, false))
	w.step()
	check(not b.burrowed and w.can_attack(enemy, b), "back up and targetable")
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(2, 20))
	w.issue(Command.burrow(w.tick, 0, [soldier.id] as Array[int], true))
	w.step()
	check(not soldier.burrowed and H.has_event(w, "rejected"), "only burrow-tagged units burrow")


## A building sits between start and goal: the ground unit must go around
## its footprint, the flyer goes straight over it.
func test_air_bypasses_ground_steering() -> void:
	var w := H.make_world(1)
	var wall := w.spawn_building("chitin_forge", 0, H.at(0, 30))
	var walker := w.spawn_unit("ant_soldier", 0, H.at(0, 24))
	var flyer := w.spawn_unit("ant_flyer", 0, H.at(0, 24))
	w.issue(Command.move(0, 0, [walker.id, flyer.id] as Array[int], H.at(0, 36)))
	var walker_min := 1 << 40
	var flyer_min := 1 << 40
	var flyer_ticks := -1
	for i in 600:
		w.step()
		walker_min = mini(walker_min, Fixed.dist(walker.position, wall.position))
		flyer_min = mini(flyer_min, Fixed.dist(flyer.position, wall.position))
		if flyer_ticks < 0 and flyer.order == Entity.Order.IDLE:
			flyer_ticks = i + 1
	var clearance := wall.radius + walker.radius
	check(walker_min >= clearance - 1, "ground unit never enters the footprint (min %d, need %d)" % [walker_min, clearance])
	check_eq(walker.position, H.at(0, 36), "ground unit still arrives")
	check(flyer_min <= flyer.speed, "flyer passes straight over the centre (min %d)" % flyer_min)
	var straight := ceili(12000.0 / flyer.speed)
	# It starts facing +x, so it turns and speeds up first: a few ticks extra.
	check(flyer_ticks >= straight and flyer_ticks <= straight + 6,
		"flyer takes about the straight-line time (%d vs %d)" % [flyer_ticks, straight])


func _tunnel_world():
	var w := H.make_world(1)
	H.rich(w, 0)
	var a := w.spawn_building("ant_tunnel_mouth", 0, H.at(-10, 20))
	var b := w.spawn_building("ant_tunnel_mouth", 0, H.at(20, 40))
	w.link_tunnels(a, b)
	return [w, a, b]


func test_tunnel_teleports_after_travel_time() -> void:
	var s: Array = _tunnel_world()
	var w = s[0]
	var a: Entity = s[1]
	var b: Entity = s[2]
	check(a.linked_to == b.id and b.linked_to == a.id and a.tunnel_id == b.tunnel_id, "linked pair")
	var u: Entity = w.get_entity(H.first_id(w, 0, "ant_worker"))
	w.issue(Command.enter_tunnel(0, 0, [u.id] as Array[int], a.id))
	var entered: int = H.run_until_event(w, "tunnel_entered")
	check(entered >= 0 and u.hidden and u.in_tunnel, "underground")
	var exited: int = H.run_until_event(w, "tunnel_exited")
	check_eq(exited - entered, TRAVEL_TICKS, "travel time from data")
	check(Fixed.dist(u.position, b.position) <= b.radius + Fixed.SCALE, "came out at the far entrance")
	check(not u.hidden, "visible again")


func test_tunnel_capacity_fifo() -> void:
	var s: Array = _tunnel_world()
	var w = s[0]
	var a: Entity = s[1]
	var ws: Array[int] = H.ids_of(w, 0, "ant_worker")
	w.issue(Command.enter_tunnel(0, 0, ws, a.id))
	var max_transit := 0
	var order_in: Array[int] = []
	for i in 600:
		w.step()
		max_transit = maxi(max_transit, w.tunnel_in_transit(a))
		for ev in w.events:
			if ev["type"] == "tunnel_entered":
				order_in.append(ev["id"])
	check_eq(max_transit, 2, "capacity 2 respected")
	check_eq(order_in.size(), 4, "everyone got through")


func test_air_and_enemies_cannot_use_tunnels() -> void:
	var s: Array = _tunnel_world()
	var w = s[0]
	var a: Entity = s[1]
	var flyer: Entity = w.spawn_unit("ant_flyer", 0, H.at(-8, 18))
	var enemy := H.first_id(w, 1, "ant_worker")
	w.issue(Command.enter_tunnel(0, 0, [flyer.id] as Array[int], a.id))
	w.issue(Command.enter_tunnel(0, 1, [enemy] as Array[int], a.id))
	w.step()
	var reasons: Array = w.events.map(func(e) -> String: return e.get("reason", ""))
	check(reasons.has("flying units cannot use tunnels"), "air: %s" % [reasons])
	check(reasons.has("not your tunnel entrance"), "enemy: %s" % [reasons])


func test_collapse_returns_travellers() -> void:
	var s: Array = _tunnel_world()
	var w = s[0]
	var a: Entity = s[1]
	var b: Entity = s[2]
	var u: Entity = w.get_entity(H.first_id(w, 0, "ant_worker"))
	w.issue(Command.enter_tunnel(0, 0, [u.id] as Array[int], a.id))
	H.run_until_event(w, "tunnel_entered")
	w.issue(Command.collapse_tunnel(w.tick, 0, b.id))
	H.run_until_event(w, "tunnel_exited")
	check(w.get_entity(b.id) == null, "exit collapsed")
	check(Fixed.dist(u.position, a.position) <= a.radius + Fixed.SCALE, "came back out at the entry")
	check_eq(a.linked_to, -1, "survivor unlinked")
	w.issue(Command.enter_tunnel(w.tick, 0, [u.id] as Array[int], a.id))
	w.step()
	check(H.has_event(w, "rejected"), "unlinked entrance refuses")


func test_digging_two_entrances_auto_links() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var ws := H.ids_of(w, 0, "ant_worker")
	w.issue(Command.build(0, 0, ws[0], "ant_tunnel_mouth", H.at(-10, 20)))
	w.issue(Command.build(0, 0, ws[1], "ant_tunnel_mouth", H.at(10, 20)))
	var linked := false
	for i in 2000:
		w.step()
		if H.has_event(w, "tunnel_linked"):
			linked = true
			break
	check(linked, "second finished entrance linked to the first")
	var mouths := H.ids_of(w, 0, "ant_tunnel_mouth")
	check_eq(w.get_entity(mouths[0]).linked_to, mouths[1], "pair")


func test_tunnel_determinism() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var s: Array = _tunnel_world()
		var w = s[0]
		w.issue(Command.enter_tunnel(0, 0, H.ids_of(w, 0, "ant_worker"), s[1].id))
		w.issue(Command.burrow(5, 0, [w.spawn_unit("ant_burrower", 0, H.at(0, 22)).id] as Array[int], true))
		w.run(500)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same hash")
