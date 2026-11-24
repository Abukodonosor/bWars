## Combat, auto-acquire, attack-move, death, building destruction, victory.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")


## Open ground far from both bases.
func _arena() -> World:
	return H.make_world(1)


func test_armor_formula() -> void:
	check_eq(World.damage_against(12, 0), 12, "no armor")
	check_eq(World.damage_against(12, 2), 10, "2 armor: 12*100/112")
	check_eq(World.damage_against(1, 50), 1, "always at least 1")


func test_melee_hits_on_cooldown_and_kills() -> void:
	var w := _arena()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := w.spawn_unit("ant_worker", 1, H.at(31, 30))
	w.issue(Command.attack(0, 0, [a.id] as Array[int], b.id))
	var hits := 0
	var died_tick := -1
	for i in 600:
		w.step()
		for ev in w.events:
			if ev["type"] == "attacked" and ev["attacker"] == a.id:
				hits += 1
				check(not ev["ranged"], "melee flagged melee")
			if ev["type"] == "died" and ev["id"] == b.id:
				died_tick = w.tick
		if died_tick >= 0:
			break
	# Soldier fixture: 8 dmg, cooldown 1.2 s; worker 40 hp, 0 armor -> 5 hits.
	check_eq(hits, 5, "five hits to kill 40 hp")
	check(w.get_entity(b.id) == null, "dead and removed")
	check_eq(a.order, Entity.Order.IDLE, "attack order ends with the target")


func test_ranged_attacks_from_range_without_closing() -> void:
	var w := _arena()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var t := w.spawn_unit("ant_soldier", 1, H.at(34, 30))
	t.speed = 0
	w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
	var start := s.position
	check(H.run_until_event(w, "attacked") >= 0, "fires")
	check_eq(s.position, start, "4 units away is inside 4.5 range: no walking")
	check(w.events.any(func(e) -> bool: return e["type"] == "attacked" and e["ranged"]), "flagged ranged")


func test_melee_chases_out_of_range_target() -> void:
	var w := _arena()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := w.spawn_unit("ant_worker", 1, H.at(36, 30))
	w.issue(Command.attack(0, 0, [a.id] as Array[int], b.id))
	check(H.run_until_event(w, "attacked") >= 0, "closes in and hits")
	check(Fixed.dist(a.position, b.position) <= a.radius + b.radius + w.data.units["ant_soldier"].attack_range,
		"in melee range when striking")


func test_idle_units_auto_acquire_in_sight() -> void:
	var w := _arena()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var near := w.spawn_unit("ant_worker", 1, H.at(35, 30))
	var far := w.spawn_unit("ant_worker", 1, H.at(30, 45))
	w.step()
	check_eq(a.attack_target, near.id, "nearest enemy in sight")
	check(far.id != a.attack_target, "out of sight ignored")


func test_move_ignores_enemies_attack_move_fights() -> void:
	var w := _arena()
	var mover := w.spawn_unit("ant_soldier", 0, H.at(20, 30))
	var amover := w.spawn_unit("ant_soldier", 0, H.at(20, 32))
	var blocker := w.spawn_unit("ant_worker", 1, H.at(26, 31))
	blocker.speed = 0
	w.issue(Command.move(0, 0, [mover.id] as Array[int], H.at(40, 30)))
	w.issue(Command.attack_move(0, 0, [amover.id] as Array[int], H.at(40, 32)))
	var mover_hit := false
	for i in 800:
		w.step()
		for ev in w.events:
			if ev["type"] == "attacked" and ev["attacker"] == mover.id:
				mover_hit = true
	check(not mover_hit, "plain move never attacks")
	check(w.get_entity(blocker.id) == null, "attack-move killed the enemy on the way")
	check_eq(amover.position, H.at(40, 32), "and then finished the move")


func test_air_and_burrow_rules_hold_in_combat() -> void:
	var w := _arena()
	var melee := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var flyer := w.spawn_unit("ant_flyer", 1, H.at(31, 30))
	flyer.speed = 0
	w.run(100)
	check_eq(flyer.hp, 80, "melee never hits the flyer")
	check(melee.attack_target != flyer.id, "and never acquires it")
	var aa := w.spawn_unit("ant_spitter", 0, H.at(30, 31))
	w.run(100)
	check(flyer.hp < 80, "anti-air does")
	var mole := w.spawn_unit("ant_burrower", 1, H.at(29, 30))
	w.issue(Command.burrow(w.tick, 1, [mole.id] as Array[int], true))
	w.run(100)
	check_eq(mole.hp, 200, "burrowed unit untouched")
	check(aa != null, "sanity")


func test_neutral_creeps_fight_players() -> void:
	var w := _arena()
	var creep := w.spawn_unit("ant_soldier", -1, H.at(30, 30))
	var mine := w.spawn_unit("ant_soldier", 0, H.at(33, 30))
	check(w.can_attack(mine, creep), "players can attack creeps")
	check(w.can_attack(creep, mine), "creeps attack players")
	w.step()
	check_eq(creep.attack_target, mine.id, "idle creep acquires a player unit in sight")
	var other_creep := w.spawn_unit("ant_worker", -1, H.at(31, 30))
	check(not w.can_attack(creep, other_creep), "creeps do not fight each other")
	w.run(1500)
	check(not w.game_over, "creeps dying never ends the match")


func test_invulnerable_buildings_cannot_be_targeted() -> void:
	var w := _arena()
	w.data.buildings["chitin_forge"].tags.append("invulnerable")
	var a := w.spawn_unit("ant_soldier", 1, H.at(10, 0))
	var forge := w.get_entity(H.first_id(w, 0, "chitin_forge"))
	check(not w.can_attack(a, forge), "rule")
	w.issue(Command.attack(0, 1, [a.id] as Array[int], forge.id))
	w.step()
	check(H.has_event(w, "rejected"), "order rejected")


func test_destroying_all_buildings_ends_the_match() -> void:
	var w := _arena()
	# Give player 0 an army next to player 1's base.
	var army: Array[int] = []
	for i in 6:
		army.append(w.spawn_unit("ant_soldier", 0, H.at(64 + i, 6)).id)
	var p1_buildings := H.ids_of(w, 1, "ant_hive") + H.ids_of(w, 1, "chitin_forge")
	for b in p1_buildings:
		w.issue(Command.attack(0, 0, army, b, true))
	var over_tick := -1
	for i in 20000:
		w.step()
		if w.game_over:
			over_tick = w.tick
			break
	check(over_tick > 0, "match ended")
	check_eq(w.winner, 0, "player 0 wins")
	check_eq(w.defeated, [1] as Array[int], "player 1 defeated")


func test_combat_determinism() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var w := _arena()
		for i in 4:
			w.spawn_unit("ant_soldier", 0, H.at(28, 28 + i))
			w.spawn_unit("ant_spitter", 1, H.at(36, 28 + i))
		w.issue(Command.attack_move(0, 0, H.ids_of(w, 0, "ant_soldier"), H.at(40, 30)))
		w.run(600)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same fight, same hash")


func test_hold_position_fights_in_range_but_never_chases() -> void:
	var w := _arena()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var far := w.spawn_unit("ant_worker", 1, H.at(34, 30))
	far.speed = 0
	w.issue(Command.hold(0, 0, [a.id] as Array[int]))
	var start := a.position
	for i in 60:
		w.step()
	check_eq(a.order, Entity.Order.HOLD, "stays on hold")
	check_eq(a.position, start, "does not walk to an enemy inside acquire range")
	check_eq(far.hp, 40, "out-of-reach enemy untouched")
	var near := w.spawn_unit("ant_worker", 1, H.at(31, 30))
	near.speed = 0
	check(H.run_until_event(w, "attacked") >= 0, "hits an enemy in melee reach")
	check_eq(a.position, start, "still on the spot")


## Regression: overlapping bodies (gap < 0) used to count as "inside
## min_range" even for attacks without one, so touching units never fought.
func test_overlapping_units_still_fight() -> void:
	var w := _arena()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := w.spawn_unit("ant_worker", 1, H.at(30.3, 30))
	w.issue(Command.attack(0, 0, [a.id] as Array[int], b.id))
	check(H.run_until_event(w, "attack_windup", 40) >= 0, "attacks a target its body overlaps")
	var c := w.spawn_unit("ant_soldier", 0, H.at(40, 40))
	w.spawn_unit("ant_worker", 1, H.at(40.2, 40))
	check(H.run_until_event(w, "attack_windup", 40) >= 0 and c.attack_target >= 0, "auto-acquires an overlapping enemy")
