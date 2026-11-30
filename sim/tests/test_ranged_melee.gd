## Melee vs ranged attacks: windups, projectiles (travel, miss, homing vs
## ballistic) and splash. Range, layers, damage table, target preference and
## determinism are in test_ranged_melee_2.gd.
extends "test_ranged_melee_base.gd"


# --- Melee ---

func test_melee_strikes_when_windup_completes() -> void:
	var w := _world()
	w.data.units["ant_soldier"].attack_windup_ticks = 6
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := _hold(w.spawn_unit("ant_worker", 1, H.at(31, 30)))
	var ev := _run(w, 7)
	var windups := _of(ev, "attack_windup")
	var hits := _of(ev, "attack_hit")
	check_eq(windups.size(), 1, "one windup")
	check_eq(windups[0]["kind"], "melee", "kind")
	check_eq(windups[0]["windup_ticks"], 6, "windup length reported")
	check_eq(hits.size(), 1, "one strike")
	check_eq(hits[0]["tick"] - windups[0]["tick"], 6, "strike lands windup ticks later")
	check(hits[0]["hit"], "target still in reach")
	check_eq(b.hp, 40 - 8, "damage applied on the strike, not on windup start")
	check_eq(_of(ev, "damaged")[0]["tick"], hits[0]["tick"], "damaged with the strike")
	check(a.alive, "sanity")


func test_melee_closes_to_contact_range_first() -> void:
	var w := _world()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := w.spawn_unit("ant_worker", 1, H.at(36, 30))
	w.issue(Command.attack(0, 0, [a.id] as Array[int], b.id))
	var t := H.run_until_event(w, "attack_windup")
	check(t > 0, "walks before swinging")
	check(Fixed.dist(a.position, b.position) - a.radius - b.radius <= w.data.units["ant_soldier"].attack_range,
		"in contact range when the swing starts")


func test_melee_whiffs_if_target_escapes_during_windup() -> void:
	var w := _world()
	w.data.units["ant_soldier"].attack_windup_ticks = 10
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := w.spawn_unit("ant_worker", 1, H.at(31, 30))
	b.speed = Fixed.SCALE / 2
	w.step()
	check(H.has_event(w, "attack_windup"), "swing started")
	w.issue(Command.move(w.tick, 1, [b.id] as Array[int], H.at(45, 30)))
	var ev := _run(w, 10)
	var hits := _of(ev, "attack_hit")
	check_eq(hits.size(), 1, "the swing resolves")
	check(not hits[0]["hit"], "and misses a target that ran out of reach")
	check_eq(b.hp, 40, "no damage")
	check(a.alive, "sanity")


func test_new_order_cancels_windup_and_refunds_cooldown() -> void:
	var w := _world()
	w.data.units["ant_soldier"].attack_windup_ticks = 10
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	_hold(w.spawn_unit("ant_worker", 1, H.at(31, 30)))
	w.step()
	w.issue(Command.move(w.tick, 0, [a.id] as Array[int], H.at(20, 30)))
	w.step()
	check(H.has_event(w, "attack_cancelled"), "cancel reported")
	check_eq(a.windup_timer, 0, "windup dropped")
	check_eq(a.attack_cooldown, 0, "cooldown refunded: nothing was thrown")


func test_attacks_start_exactly_cooldown_apart() -> void:
	var w := _world()
	w.data.units["ant_soldier"].attack_windup_ticks = 5
	w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var b := _hold(w.spawn_unit("ant_worker", 1, H.at(31, 30)))
	b.hp = 1000
	var starts := _of(_run(w, 100), "attack_windup")
	var cd: int = w.data.units["ant_soldier"].attack_cooldown_ticks
	check(starts.size() >= 3, "several attacks")
	for i in range(1, starts.size()):
		check_eq(starts[i]["tick"] - starts[i - 1]["tick"], cd, "period = cooldown, windup included")


# --- Ranged and projectiles ---

func test_ranged_stops_at_range_and_fires_projectile_with_travel_time() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var t := _hold(w.spawn_unit("ant_worker", 1, H.at(40, 30)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
	check(H.run_until_event(w, "projectile_spawned") >= 0, "fires")
	var gap := Fixed.dist(s.position, t.position) - s.radius - t.radius
	var rng: int = w.data.units["ant_spitter"].attack_range
	check(gap <= rng and gap > rng - w.data.units["ant_spitter"].speed - 1, "stopped right at max range (gap %d)" % gap)
	check_eq(w.projectiles().size(), 1, "projectile is in the state")
	check_eq(t.hp, 40, "no damage at launch")
	var spawned := _of(w.events, "projectile_spawned")[0]
	var p = w.projectiles()[0]
	w.step()
	check(p.velocity != Vector2i.ZERO, "velocity exposed")
	check_eq(p.velocity.x, w.data.units["ant_spitter"].projectile_speed, "moves at projectile speed")
	var impact_tick := H.run_until_event(w, "projectile_impact")
	var dist := Fixed.dist(spawned["pos"], spawned["aim"])
	var speed: int = spawned["speed"]
	check_eq(impact_tick - spawned["tick"], (dist + speed - 1) / speed, "travel time = distance / speed")
	check_eq(t.hp, 40 - 10, "damage on impact")
	check(w.projectiles().is_empty(), "removed after impact")


func test_projectile_misses_when_target_dies_in_flight() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var t := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 30)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
	w.step()
	check_eq(w.projectiles().size(), 1, "in flight")
	# Something else finishes the target before the shot lands.
	t.hp = 1
	var killer := w.spawn_unit("ant_soldier", 0, H.at(35, 30))
	w.issue(Command.attack(w.tick, 0, [killer.id] as Array[int], t.id))
	var ev := _run(w, 20)
	var impacts := _of(ev, "projectile_impact")
	check_eq(impacts.size(), 1, "shot still lands somewhere")
	check(not impacts[0]["hit"], "and misses")
	check(_of(ev, "damaged").all(func(e: Dictionary) -> bool: return e["attacker"] == killer.id), "only the melee hit did damage")
	check_eq(_of(ev, "died").size(), 1, "died once")
	check(w.projectiles().is_empty(), "gone")


func test_projectile_misses_target_that_burrows() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var mole := _hold(w.spawn_unit("ant_burrower", 1, H.at(35, 30)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], mole.id))
	w.step()
	w.issue(Command.burrow(w.tick, 1, [mole.id] as Array[int], true))
	var ev := _run(w, 20)
	check(not _of(ev, "projectile_impact")[0]["hit"], "vanished target is missed")
	check_eq(mole.hp, 200, "untouched")


func test_ballistic_misses_a_moving_target_homing_does_not() -> void:
	for homing in [false, true]:
		var w := _world()
		w.data.units["ant_spitter"].projectile_homing = homing
		w.data.units["ant_spitter"].projectile_speed = Fixed.speed_per_tick(5.0)
		var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
		var t := w.spawn_unit("ant_worker", 1, H.at(34, 30))
		w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
		w.step()
		# Sidestep right after the launch.
		w.issue(Command.move(w.tick, 1, [t.id] as Array[int], H.at(34, 40)))
		var ev := _run(w, 40)
		var impact := _of(ev, "projectile_impact")[0]
		check_eq(impact["hit"], homing, "homing=%s hit=%s" % [homing, impact["hit"]])
		check_eq(t.hp, 30 if homing else 40, "damage only when it connects (homing=%s)" % homing)


func test_ballistic_hits_a_target_that_stood_still() -> void:
	var w := _world()
	w.data.units["ant_spitter"].projectile_homing = false
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var t := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 30)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
	var ev := _run(w, 15)
	check(_of(ev, "projectile_impact")[0]["hit"], "hit")
	check_eq(t.hp, 30, "damaged")


func test_kill_by_late_projectile_keeps_the_shooters_new_order() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var first := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 30)))
	var second := _hold(w.spawn_unit("ant_worker", 1, H.at(30, 34)))
	first.hp = 1
	w.issue(Command.attack(0, 0, [s.id] as Array[int], first.id))
	w.step()
	w.issue(Command.attack(w.tick, 0, [s.id] as Array[int], second.id))
	check(H.run_until_event(w, "died", 20) >= 0, "the first shot kills")
	check_eq(s.order, Entity.Order.ATTACK, "still on the newer attack order")
	check_eq(s.attack_target, second.id, "against the second target")


func test_homing_shot_fizzles_when_outrun() -> void:
	var w := _world()
	w.data.units["ant_spitter"].projectile_speed = 10
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var t := w.spawn_unit("ant_worker", 1, H.at(34, 30))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
	w.step()
	w.issue(Command.move(w.tick, 1, [t.id] as Array[int], H.at(300, 30)))
	w.issue(Command.stop(w.tick, 0, [s.id] as Array[int]))
	var ev := _run(w, 260)
	var impacts := _of(ev, "projectile_impact")
	check_eq(impacts.size(), 1, "resolved once")
	check(impacts[0]["expired"] and not impacts[0]["hit"], "expired without hitting")
	check(w.projectiles().is_empty(), "removed")


# --- Splash ---

func test_splash_hits_nearby_enemies_only() -> void:
	var w := _world()
	var ud: GameData.UnitDef = w.data.units["ant_spitter"]
	ud.splash_radius = Fixed.from_float(1.5)
	ud.attack_targets = ["ground"]
	# The flyer is only a splash bystander; it overlaps the friendly worker and
	# would otherwise (rightly) bite it and add its own damaged event.
	w.data.units["ant_flyer"].attack_damage = 0
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var primary := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 30)))
	var near := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 31.5)))
	var far := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 33)))
	var friend := _hold(w.spawn_unit("ant_worker", 0, H.at(35, 30)))
	var flyer := _hold(w.spawn_unit("ant_flyer", 1, H.at(34.5, 30)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], primary.id))
	var ev := _run(w, 12)
	check_eq(primary.hp, 30, "primary full damage")
	check_eq(near.hp, 30, "splash: full damage inside radius + body")
	check_eq(far.hp, 40, "outside the splash")
	check_eq(friend.hp, 40, "no friendly fire")
	check_eq(flyer.hp, 80, "ground-only splash skips flyers")
	var dmg := _of(ev, "damaged")
	check_eq(dmg.size(), 2, "two damaged events")
	check(not dmg[0]["splash"] and dmg[1]["splash"], "primary first, splash flagged")


func test_ballistic_miss_still_splashes_the_impact_point() -> void:
	var w := _world()
	var ud: GameData.UnitDef = w.data.units["ant_spitter"]
	ud.projectile_homing = false
	ud.splash_radius = Fixed.from_float(1.0)
	ud.projectile_speed = Fixed.speed_per_tick(5.0)
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var runner := w.spawn_unit("ant_worker", 1, H.at(34, 30))
	var bystander := _hold(w.spawn_unit("ant_worker", 1, H.at(34, 31)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], runner.id))
	w.step()
	w.issue(Command.move(w.tick, 1, [runner.id] as Array[int], H.at(34, 20)))
	var ev := _run(w, 30)
	check(not _of(ev, "projectile_impact")[0]["hit"], "primary dodged")
	check_eq(runner.hp, 40, "runner untouched")
	check_eq(bystander.hp, 30, "but the spot still gets splashed")


func test_melee_splash_cleaves_around_the_target() -> void:
	var w := _world()
	w.data.units["ant_soldier"].splash_radius = Fixed.from_float(1.0)
	w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var a := _hold(w.spawn_unit("ant_worker", 1, H.at(31, 30)))
	var b := _hold(w.spawn_unit("ant_worker", 1, H.at(31.5, 31.2)))
	_run(w, 1)
	check_eq(a.hp, 32, "target hit")
	check_eq(b.hp, 32, "neighbour cleaved")
