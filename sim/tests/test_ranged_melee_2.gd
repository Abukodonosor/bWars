## Melee vs ranged attacks, part 2: range edge cases, layers, damage table,
## target preference, fight outcomes and determinism of a large mixed battle.
extends "test_ranged_melee_base.gd"


# --- Range edge cases ---

func test_exact_max_range_fires_one_step_beyond_walks() -> void:
	for extra in [0, 1]:
		var w := _world()
		var ud: GameData.UnitDef = w.data.units["ant_spitter"]
		var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
		var t := w.spawn_unit("ant_worker", 1, Vector2i.ZERO)
		_hold(t)
		t.position = s.position + Vector2i(ud.attack_range + s.radius + t.radius + extra, 0)
		w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
		var start := s.position
		w.step()
		if extra == 0:
			check(H.has_event(w, "attack_windup"), "gap == range: fires")
			check_eq(s.position, start, "without moving")
		else:
			check(not H.has_event(w, "attack_windup"), "gap == range + 1: no attack yet")
			check(s.position != start, "walks in")


func test_min_range_holds_fire_without_kiting() -> void:
	var w := _world()
	var ud: GameData.UnitDef = w.data.units["ant_spitter"]
	ud.attack_min_range = Fixed.from_float(2.0)
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var close := _hold(w.spawn_unit("ant_worker", 1, Vector2i.ZERO))
	close.position = s.position + Vector2i(ud.attack_min_range + s.radius + close.radius - 1, 0)
	w.issue(Command.attack(0, 0, [s.id] as Array[int], close.id))
	var start := s.position
	var ev := _run(w, 40)
	check(_of(ev, "attack_windup").is_empty(), "inside min range: no shot")
	check_eq(s.position, start, "and no automatic backing off")
	close.position.x += 1
	w.step()
	check(H.has_event(w, "attack_windup"), "gap == min range: fires")


func test_auto_acquire_skips_targets_inside_min_range() -> void:
	var w := _world()
	w.data.units["ant_spitter"].attack_min_range = Fixed.from_float(2.0)
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	_hold(w.spawn_unit("ant_worker", 1, H.at(31.5, 30)))
	var far := _hold(w.spawn_unit("ant_worker", 1, H.at(35, 30)))
	w.step()
	check_eq(s.attack_target, far.id, "picks the one it can shoot")


# --- Layers ---

func test_air_targeting_rules() -> void:
	var w := _world()
	var melee := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var flyer := _hold(w.spawn_unit("ant_flyer", 1, H.at(31, 30)))
	check(not w.can_attack(melee, flyer), "ground-only melee cannot hit air")
	var aa := w.spawn_unit("ant_spitter", 0, H.at(30, 33))
	check(w.can_attack(aa, flyer), "can_target_air ranged can")
	var sd: GameData.UnitDef = w.data.units["ant_spitter"]
	sd.attack_targets = ["ground"]
	check(not w.can_attack(aa, flyer), "switching off air removes it")
	sd.attack_targets = ["ground", "air"]
	var ev := _run(w, 30)
	var spawned := _of(ev, "projectile_spawned")
	check(not spawned.is_empty() and spawned[0]["target_air"], "projectile knows it flies at a flyer")
	check(flyer.hp < 80, "and hits it")
	check(_of(ev, "attack_windup").all(func(e: Dictionary) -> bool: return e["attacker"] != melee.id), "melee never swung")
	# The flyer's own attack is ground-only: it fights back against ground units.
	check(w.can_attack(flyer, melee), "air unit with a ground attack hits ground")
	check(not w.can_attack(flyer, w.spawn_unit("ant_flyer", 0, H.at(40, 40))), "but not other flyers")


# --- Damage table and bonuses ---

func test_damage_table_and_bonus_vs() -> void:
	var w := _world()
	w.data.damage_table = {"acid": {"structure": 150, "medium": 100}, "pierce": {"armored": 60}}
	var ud: GameData.UnitDef = w.data.units["ant_spitter"]
	ud.attack_damage = 20
	var hive := w.spawn_building("ant_hive", 1, H.at(10, 10))
	var hive_armor: int = w.data.buildings["ant_hive"].armor
	ud.damage_type = "acid"
	check_eq(w.combat.damage_for(ud, hive), World.damage_against(30, hive_armor), "acid x1.5 vs structure")
	var tank := w.spawn_unit("ant_worker", 1, H.at(20, 20))
	w.data.units["ant_worker"].armor_type = "armored"
	ud.damage_type = "pierce"
	check_eq(w.combat.damage_for(ud, tank), 12, "pierce x0.6 vs armored")
	w.data.units["ant_worker"].tags.append("worker")
	ud.bonus_vs = {"worker": 150, "builder": 200}
	# 20 * 60% * 150% * 200% = 36 (tag order cannot change the result).
	check_eq(w.combat.damage_for(ud, tank), 36, "bonus_vs multiplies per matching tag")
	w.data.damage_table = {"pierce": {"armored": 0}}
	check_eq(w.combat.damage_for(ud, tank), 0, "a 0% entry means immune")


# --- Target preference ---

func test_auto_acquire_prefers_units_that_can_hurt_it() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	_hold(w.spawn_unit("ant_worker", 1, H.at(32, 30)))   # nearest, harmless
	w.spawn_building("ant_hive", 1, H.at(30, 26))         # buildings rank last
	var threat := _hold(w.spawn_unit("ant_soldier", 1, H.at(35, 30)))
	w.step()
	check_eq(s.attack_target, threat.id, "the soldier, though the worker is closer")


func test_switches_to_a_threat_that_shows_up() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var worker := _hold(w.spawn_unit("ant_worker", 1, H.at(33, 30)))
	w.step()
	check_eq(s.attack_target, worker.id, "only option")
	var threat := _hold(w.spawn_unit("ant_soldier", 1, H.at(30, 34)))
	_run(w, 40)
	check_eq(s.attack_target, threat.id, "retargets the unit that can fight back")


# --- Outcomes ---

## Two equal melee lines; one side also gets a spitter in the back row. The
## spitter's free damage must decide the fight.
func test_ranged_support_wins_an_even_melee_fight() -> void:
	var w := _world()
	for i in 3:
		w.spawn_unit("ant_soldier", 0, H.at(30, 28 + i * 1.5))
		w.spawn_unit("ant_soldier", 1, H.at(34, 28 + i * 1.5))
	w.spawn_unit("ant_spitter", 1, H.at(37, 29.5))
	w.issue(Command.attack_move(0, 0, H.ids_of(w, 0, "ant_soldier"), H.at(40, 30)))
	w.issue(Command.attack_move(0, 1, H.ids_of(w, 1, "ant_soldier"), H.at(25, 30)))
	w.run(2000)
	check_eq(w.count_units(0, "ant_soldier"), 0, "side without support wiped")
	check(w.count_units(1, "ant_soldier") + w.count_units(1, "ant_spitter") > 0, "supported side survives")


## A ranged unit that cannot shoot up close loses to melee that reaches it.
func test_melee_that_reaches_a_min_range_shooter_wins() -> void:
	var w := _world()
	w.data.units["ant_spitter"].attack_min_range = Fixed.from_float(1.5)
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	var m := w.spawn_unit("ant_soldier", 1, H.at(31.2, 30))
	w.run(1500)
	check(not s.alive and m.alive, "melee wins inside the dead zone")
	check_eq(m.hp, 120, "without taking a hit")


## A lone spitter gets free shots while a slow soldier crosses its range, so
## it wins a duel it loses standing face to face. Numbers: the soldier needs
## 22 hits (504 ticks after contact); the spitter needs 19 shots (540 ticks
## after its first), so it needs a > 36-tick head start; crossing 4 world
## units at 1/s gives it 80.
func test_range_advantage_decides_a_duel() -> void:
	var results := []
	for start in [1.0, 7.0]:
		var w := _world()
		w.data.units["ant_spitter"].attack_damage = 7
		var s := _hold(w.spawn_unit("ant_spitter", 0, H.at(30, 30)))
		var m := w.spawn_unit("ant_soldier", 1, H.at(30 + start, 30))
		m.hp = 110
		m.speed = Fixed.speed_per_tick(1.0)
		w.run(2000)
		results.append(s.alive)
	check(not results[0], "face to face the soldier wins")
	check(results[1], "from range the spitter wins")


# --- Determinism ---

## Every combat feature at once, both players, then compared tick by tick.
func _battle(seed_value: int) -> World:
	var w := World.new(H.fixture_data(), seed_value, 2)
	w.data.units["ant_spitter"].projectile_homing = false
	w.data.units["ant_spitter"].splash_radius = Fixed.from_float(1.0)
	w.data.units["ant_spitter"].attack_windup_ticks = 6
	w.data.units["ant_soldier"].attack_windup_ticks = 4
	w.data.units["ant_soldier"].splash_radius = Fixed.from_float(0.5)
	w.data.units["ant_flyer"].attack_windup_ticks = 3
	w.data.units["ant_burrower"].bonus_vs = {"melee": 150}
	w.data.damage_table = {"pierce": {"medium": 90}, "bite": {"medium": 110}}
	var kinds := ["ant_soldier", "ant_spitter", "ant_flyer", "ant_burrower", "ant_worker"]
	for p in 2:
		for i in 30:
			var x := 20.0 + p * 16.0 + float(i % 5) * 1.3
			var y := 20.0 + float(i / 5) * 1.6
			w.spawn_unit(kinds[i % kinds.size()], p, H.at(x, y))
	var hive := w.spawn_building("ant_hive", 1, H.at(46, 26))
	for p in 2:
		var ids: Array[int] = []
		for e in w.entities():
			if e.owner == p and e.is_unit():
				ids.append(e.id)
		w.issue(Command.attack_move(5, p, ids, H.at(36 - p * 16, 26)))
	w.issue(Command.attack(120, 0, H.ids_of(w, 0, "ant_spitter"), hive.id))
	return w


func test_big_mixed_battle_is_deterministic() -> void:
	var a := _battle(42)
	var b := _battle(42)
	var fired := 0
	var died := 0
	for i in 1500:
		a.step()
		b.step()
		fired += _of(a.events, "projectile_spawned").size()
		died += _of(a.events, "died").size()
		if a.state_hash() != b.state_hash():
			check(false, "desync at tick %d" % a.tick)
			return
	check(fired > 20, "projectiles flew (%d)" % fired)
	check(died > 20, "real casualties (%d)" % died)


func test_projectiles_feed_the_state_hash() -> void:
	var w := _world()
	var s := w.spawn_unit("ant_spitter", 0, H.at(30, 30))
	_hold(w.spawn_unit("ant_worker", 1, H.at(34, 30)))
	w.issue(Command.attack(0, 0, [s.id] as Array[int], H.first_id(w, 1, "ant_worker")))
	w.step()
	var h := w.state_hash()
	w.projectiles()[0].position.x += 1
	check(w.state_hash() != h, "projectile position is hashed")
