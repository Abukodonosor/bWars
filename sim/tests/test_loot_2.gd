## Loot, part 2: every pickup kind's effect, buff stacking, venom charges,
## despawn, and a determinism hash over a scripted session.
extends "test_loot_base.gd"


# --- Effects ---

func test_resin_buff_and_stacking() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var base := w._armor(u)
	w.spawn_pickup("tl_resin", u.position)
	w.step()
	check_eq(w._armor(u), base + 3, "+3 armor through the buff path")
	w.spawn_pickup("tl_resin", u.position)
	w.step()
	check_eq(w._armor(u), base + 3, "the same resin refreshes, no stacking")
	for i in 3:
		w.spawn_pickup("tl_resin_stack", u.position)
		w.step()
	check_eq(w._armor(u), base + 3 + 2 * 2, "a stacking resin adds up to max_stacks 2, and combines with the other")
	w.run(Fixed.seconds_to_ticks(5) + 1)
	check_eq(w._armor(u), base, "all expired")


func test_spore_speed_and_derived_path() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var base := u.speed
	w.spawn_pickup("tl_spore", u.position)
	w.step()
	w.step()
	check_eq(u.speed, base * 150 / 100, "+50% speed")


func test_venom_charges() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_soldier", 1, H.at(1, 0))
	foe.hp = 5000
	w.spawn_pickup("tl_poison", u.position)
	w.step()
	check_eq(w.loot.venom_of(u).get("hits"), 3, "3 charged hits")
	w.spawn_pickup("tl_poison", u.position)
	w.step()
	check_eq(w.loot.venom_of(u).get("hits"), 5, "a second vial adds up to max_hits 5")
	w.issue(Command.attack(w.tick, 0, [u.id] as Array[int], foe.id))
	var hits := 0
	for t in 600:
		w.step()
		hits += H.events_of(w, "venom_hit").size()
		if w.abilities.buffs_of(foe).any(func(b) -> bool: return b.ability_id == "tl_poison"):
			pass
		if not H.events_of(w, "venom_ended").is_empty():
			break
	check_eq(hits, 5, "five poisoned hits")
	check(w.loot.venom_of(u).is_empty(), "charge spent")
	var w2 := _world()
	var v := w2.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w2.spawn_pickup("tl_poison", v.position)
	w2.step()
	var ended := H.step_until(w2, "venom_ended", Fixed.seconds_to_ticks(10) + 5)
	check(not ended.is_empty() and ended["reason"] == "expired", "unused venom wears off")


func test_essence_hero_xp_and_evolution_xp() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	w.spawn_pickup("tl_xp", q.position)
	w.step()
	check_eq(w.heroes.record_of(q).xp, 150, "hero XP")
	check_eq(w.heroes.level_of(q), 2, "levelled")
	var s := w.spawn_unit("ant_soldier", 0, H.at(10, 0))
	w.spawn_pickup("tl_xp", s.position)
	w.step()
	check_eq(w.loot.evolution_xp(s), 150, "evolution XP banked on a plain unit")
	check(not H.events_of(w, "evolution_xp").is_empty(), "event for the client")


func test_nectar_restores_mana() -> void:
	var w := _world()
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	q.ability_state.mana_milli = 0
	w.spawn_pickup("tl_nectar", q.position)
	w.step()
	check(w.abilities.mana(q) >= 80, "80 mana (plus a tick of regen)")


func test_despawn() -> void:
	var w := _world()
	w.spawn_pickup("tl_crystal", H.at(30, 30))
	var ev := H.step_until(w, "pickup_expired", 100)
	check(not ev.is_empty() and w.tick <= Fixed.seconds_to_ticks(2) + 1, "rots after 2 s")
	check(w.loot.pickups().is_empty(), "gone")


# --- Determinism ---

func test_queries_do_not_change_state() -> void:
	var w := _world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w.spawn_pickup("tl_meat", H.at(9, 9))
	w.step()
	var h := w.state_hash()
	w.loot.pickups()
	w.loot.venom_of(u)
	w.loot.evolution_xp(u)
	w.loot.can_pick(u, "tl_poison")
	w.loot.table_for_unit("ant_soldier")
	w.loot.tooltip("tl_meat")
	check_eq(w.state_hash(), h, "read-only")


## Kills, a camp roll, walking over, right-click, venom and despawn: the same
## seed and commands end on the same hash (the one reported).
static func scripted_session(seed_value: int) -> Array:
	var w := _world(seed_value)
	var q := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	var s := w.spawn_unit("ant_soldier", 0, H.at(0, 2))
	var foes: Array[Entity] = []
	for i in 3:
		var f := w.spawn_unit("ant_soldier", 1, H.at(4 + i, 1))
		f.hp = 30
		foes.append(f)
	w.drop_loot("camp:test", H.at(-6, 0))
	w.spawn_pickup("tl_poison", H.at(0, 3))
	var script := [
		[0, Command.attack_move(0, 0, [q.id, s.id] as Array[int], H.at(10, 1))],
		[200, Command.move(200, 0, [q.id] as Array[int], H.at(-6, 0))],
		[260, Command.pickup(260, 0, [s.id] as Array[int], 1)],
	]
	var counts := {}
	for t in 500:
		for entry: Array in script:
			if entry[0] == w.tick:
				w.issue(entry[1])
		w.step()
		for ev in w.events:
			if str(ev["type"]).begins_with("pickup_") or str(ev["type"]).begins_with("venom_"):
				counts[ev["type"]] = int(counts.get(ev["type"], 0)) + 1
	return [w.state_hash(), counts]


func test_scripted_session_is_deterministic() -> void:
	var r1 := scripted_session(7)
	var r2 := scripted_session(7)
	check_eq(r1[0], r2[0], "same seed and commands, same hash")
	var counts: Dictionary = r1[1]
	for type in ["pickup_dropped", "pickup_consumed", "venom_charged", "venom_hit"]:
		check(int(counts.get(type, 0)) > 0, "session exercised %s: %s" % [type, counts])
	print("    loot session hash (seed 7): %d  events %s" % [r1[0], counts])
