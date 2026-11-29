## Heroes: levels and XP, skill points and learn rules, stat growth, aura,
## death and revive, the hero limit, determinism.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

const QUEEN := "hero_test_queen"


func _queen(w: World, pos := Vector2(0, 0), owner := 0) -> Entity:
	return w.spawn_unit(QUEEN, owner, H.at(pos.x, pos.y))


func test_hero_loads_as_unit_and_hero() -> void:
	var data := H.hero_data()
	check(data.units.has(QUEEN), "hero is a unit def")
	check(data.units[QUEEN].has_tag("hero"), "tagged hero")
	check(data.heroes.has(QUEEN), "hero def")
	check_eq(data.heroes[QUEEN].abilities.size(), 4, "3 + ultimate")
	check_eq(data.abilities["test_nuke"].cast_ticks, 20, "1 s windup in ticks")
	check_eq(data.abilities["test_nuke"].cooldown_at(2), 140, "cooldown_per_level -1 s")


func test_spawned_hero_starts_at_level_one() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var r = w.heroes.record_of(q)
	check(r != null, "record")
	check_eq(r.level, 1, "level 1")
	check_eq(r.points, 1, "one skill point")
	check_eq(q.hp, 500, "base hp")
	check_eq(w.abilities.mana(q), 200, "full mana")
	check_eq(w.abilities.level_of(q, "test_nuke"), 0, "nothing learned")
	check_eq(w.abilities.level_of(q, "test_aura"), 1, "aura is innate")


func test_learn_rules() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	w.issue(Command.learn(0, 0, q.id, "test_nuke"))
	w.step()
	check_eq(w.abilities.level_of(q, "test_nuke"), 1, "learned rank 1")
	check(H.has_event(w, "ability_learned"), "event")
	w.issue(Command.learn(w.tick, 0, q.id, "test_heal"))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "no skill points"), "no points left")
	w.heroes.add_xp(q, 100)  # level 2
	w.issue(Command.learn(w.tick, 0, q.id, "test_nuke"))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "requires hero level 3"),
		"rank 2 needs hero level 3")
	w.issue(Command.learn(w.tick, 0, q.id, "test_ult"))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "requires hero level 6"),
		"ultimate needs level 6")
	w.heroes.add_xp(q, 900)  # level 6, 5 points banked
	for ab in ["test_nuke", "test_nuke", "test_ult"]:
		w.issue(Command.learn(w.tick, 0, q.id, ab))
		w.step()
	check_eq(w.abilities.level_of(q, "test_nuke"), 3, "rank 3 at level 5+")
	check_eq(w.abilities.level_of(q, "test_ult"), 1, "ultimate at 6")
	check_eq(w.heroes.record_of(q).points, 2, "6 points - 4 spent")
	w.issue(Command.learn(w.tick, 0, q.id, "test_ult"))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "requires hero level 8"),
		"ultimate rank 2 needs level 8")
	w.heroes.add_xp(q, 1900)  # level 8
	w.issue(Command.learn(w.tick, 0, q.id, "test_ult"))
	w.step()
	check_eq(w.abilities.level_of(q, "test_ult"), 2, "ultimate rank 2 at 8")


## Ten levels give ten points: 3 regular abilities x 3 ranks + 3 ultimate ranks
## is 12, so a maxed hero still has to pick which two ranks to skip.
func test_ten_levels_ten_points() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	w.heroes.add_xp(q, 3200)
	var r = w.heroes.record_of(q)
	check_eq(r.level, 10, "level 10")
	check_eq(r.points, 10, "one point per level")
	check_eq(w.heroes.xp_to_next(r), -1, "no next level")
	var spent := 0
	for ab in ["test_ult", "test_ult", "test_ult", "test_nuke", "test_nuke", "test_nuke",
			"test_heal", "test_heal", "test_heal", "test_lay_eggs", "test_lay_eggs"]:
		if w.heroes.learn_error(q, ab).is_empty():
			w.heroes.learn(q, ab)
			spent += 1
	check_eq(spent, 10, "all ten points spendable")
	check_eq(w.abilities.level_of(q, "test_ult"), 3, "ultimate ranks at 6, 8, 10")
	check_eq(w.heroes.learn_error(q, "test_lay_eggs"), "no skill points", "then out of points")


func test_xp_falls_off_with_level_difference() -> void:
	var data := H.hero_data()
	var h = data.heroes[QUEEN]
	var Heroes = load("res://sim/heroes.gd")
	check_eq(Heroes.xp_scale_pct(h, 1, 1), 100, "same level: full")
	check_eq(Heroes.xp_scale_pct(h, 1, 3), 100, "below the victim: full, never a bonus")
	check_eq(Heroes.xp_scale_pct(h, 3, 1), 60, "two levels above: -20% each")
	check_eq(Heroes.xp_scale_pct(h, 9, 1), 30, "floored at min_percent")
	var w := H.hero_world()
	var q := _queen(w)
	w.heroes.add_xp(q, 450)  # level 4
	var before: int = w.heroes.record_of(q).xp
	var victim := w.spawn_unit("ant_worker", 1, H.at(1, 1))
	victim.hp = 1
	var killer := w.spawn_unit("ant_soldier", 0, H.at(1, 2))
	w.issue(Command.attack(0, 0, [killer.id] as Array[int], victim.id))
	H.step_until(w, "died")
	# Worker tier 1 = level 1; hero level 4 is 3 above: 20 xp * 40%.
	check_eq(w.heroes.record_of(q).xp - before, 8, "falloff applied to a real kill")


func test_kill_xp_shares_and_creeps() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var other := _queen(w, Vector2(2, 0))  # bypasses the train limit on purpose
	var far := _queen(w, Vector2(40, 0))
	var victim := w.spawn_unit("ant_worker", 1, H.at(1, 1))
	victim.hp = 1
	var killer := w.spawn_unit("ant_soldier", 0, H.at(1, 2))
	w.issue(Command.attack(0, 0, [killer.id] as Array[int], victim.id))
	check(not H.step_until(w, "died").is_empty(), "victim dies")
	# Worker tier 1, no xp field: unit_base 20, split between the two heroes in range.
	check_eq(w.heroes.record_of(q).xp, 10, "half of 20")
	check_eq(w.heroes.record_of(other).xp, 10, "other half")
	check_eq(w.heroes.record_of(far).xp, 0, "out of radius")
	var creep := w.spawn_unit("test_brood", -1, H.at(41, 1))
	creep.hp = 1
	var k2 := w.spawn_unit("ant_soldier", 0, H.at(41, 2))
	w.issue(Command.attack(w.tick, 0, [k2.id] as Array[int], creep.id))
	H.step_until(w, "died")
	# Brood has xp 5, creep_percent 150 -> 7.
	check_eq(w.heroes.record_of(far).xp, 7, "creep bonus")


func test_level_up_grows_stats() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	q.hp = 400
	w.heroes.add_xp(q, 250)  # level 3
	var r = w.heroes.record_of(q)
	check_eq(r.level, 3, "two levels")
	check_eq(r.points, 3, "a point per level")
	check_eq(w.max_hp(q), 600, "500 + 2 * 50")
	check_eq(q.hp, 500, "current hp grows by the same amount")
	check_eq(w.abilities.max_mana(q), 240, "200 + 2 * 20")
	check_eq(w.abilities.attack_damage(q, 20), 28, "dmg 20 + 2 * 4")
	w.step()  # auras apply during the tick
	check_eq(w._armor(q), 2 + 1 + 2, "armor 2 + 2 * 0.5, plus own aura rank 2 (+2)")
	check_eq(w.heroes.aura_level(q), 2, "aura ranks up at level 3")
	w.heroes.add_xp(q, 100000)
	check_eq(r.level, 10, "capped at max level 10")
	check_eq(w.max_hp(q), 500 + 9 * 50 + 20 * 25, "growth to 10, plus the apex form's +20 str")


func test_level_up_event_from_kill() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	w.heroes.add_xp(q, 95)
	var victim := w.spawn_unit("ant_worker", 1, H.at(1, 0))
	victim.hp = 1
	w.issue(Command.attack(0, 0, [q.id] as Array[int], victim.id))
	var ev := H.step_until(w, "hero_level_up")
	check(not ev.is_empty(), "levels from the kill")
	check_eq(ev.get("level"), 2, "to level 2")
	check_eq(ev.get("id"), q.id, "names the hero")


func test_aura_buffs_allies_in_radius_and_lingers() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var near := w.spawn_unit("ant_soldier", 0, H.at(3, 0))
	var far := w.spawn_unit("ant_soldier", 0, H.at(20, 0))
	var enemy := w.spawn_unit("ant_soldier", 1, H.at(0, 3))
	near.hp = 100
	w.run(1)
	check_eq(w._armor(near), 3, "soldier armor 2 + aura 1")
	check_eq(w._armor(far), 2, "outside radius")
	check_eq(w._armor(enemy), 2, "enemies unaffected")
	w.run(20)
	check_eq(near.hp, 102, "aura regen 2 hp/s")
	near.position = H.at(30, 0)
	w.run(5)
	check_eq(w._armor(near), 3, "lingers briefly after leaving")
	w.run(10)
	check_eq(w._armor(near), 2, "then fades")


func _kill_hero(w: World, q: Entity) -> void:
	q.hp = 1
	var foe := w.spawn_unit("ant_soldier", 1, H.at(Fixed.to_float(q.position.x) + 1, Fixed.to_float(q.position.y)))
	w.issue(Command.attack(w.tick, 1, [foe.id] as Array[int], q.id))
	H.step_until(w, "hero_died")
	foe.alive = false


func test_death_and_revive_keeps_progress() -> void:
	var w := H.hero_world()
	var altar := w.spawn_building("test_altar", 0, H.at(10, 10))
	var q := _queen(w)
	w.heroes.add_xp(q, 100)  # level 2
	w.issue(Command.learn(0, 0, q.id, "test_nuke"))
	w.step()
	_kill_hero(w, q)
	var r = w.heroes.heroes_of(0)[0]
	check(r.dead, "record marked dead")
	check(w.get_entity(q.id) == null, "entity gone")
	check_eq(w.heroes.revive_cost(r), {"food": 60, "minerals": 120}, "60% of cost at level 2")
	var food_before: int = w.players[0]["food"]
	w.issue(Command.revive(w.tick, 0, altar.id, QUEEN))
	var t0 := w.tick
	var ev := H.step_until(w, "hero_revived", 400)
	check(not ev.is_empty(), "revived")
	check_eq(w.tick - t0, 120, "out 120 ticks after the order: 5 s + 1 s per level above 1")
	check_eq(w.players[0]["food"], food_before - 60, "paid")
	var q2: Entity = w.get_entity(ev["id"])
	check(q2 != null and q2.id != q.id, "new entity")
	check_eq(r.level, 2, "same level")
	check_eq(w.abilities.level_of(q2, "test_nuke"), 1, "skills kept")
	check_eq(q2.hp, 550, "full hp at level 2")
	check_eq(w.abilities.mana(q2), 220, "full mana")
	check(not r.dead, "alive again")


func test_revive_rejections() -> void:
	var w := H.hero_world()
	var altar := w.spawn_building("test_altar", 0, H.at(10, 10))
	var q := _queen(w)
	w.issue(Command.revive(0, 0, altar.id, QUEEN))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "no dead hero to revive"), "alive hero")
	_kill_hero(w, q)
	w.players[0]["food"] = 0
	w.issue(Command.revive(w.tick, 0, altar.id, QUEEN))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "not enough resources"), "broke")


func test_one_hero_per_player() -> void:
	var w := H.hero_world()
	w.spawn_building("ant_hive", 0, H.at(-10, -10))
	var altar := w.spawn_building("test_altar", 0, H.at(10, 10))
	w.issue(Command.train(0, 0, altar.id, QUEEN))
	w.issue(Command.train(0, 0, altar.id, QUEEN))
	w.step()
	check_eq(altar.production.size(), 1, "second queued hero refused")
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "hero limit reached"), "reason")
	check(not H.step_until(w, "trained", 400).is_empty(), "first one trains")
	check_eq(w.heroes.heroes_of(0).size(), 1, "one record")
	w.issue(Command.train(w.tick, 0, altar.id, QUEEN))
	w.step()
	check(altar.production.is_empty(), "limit counts the living hero")


func _scenario_hash(seed_value: int) -> Array[int]:
	var w := H.hero_world(seed_value)
	var q := _queen(w)
	w.heroes.add_xp(q, 450)  # level 4
	var foes: Array[int] = []
	for i in 4:
		foes.append(w.spawn_unit("ant_soldier", 1, H.at(4 + i, 2)).id)
	w.issue(Command.learn(0, 0, q.id, "test_nuke"))
	w.issue(Command.learn(0, 0, q.id, "test_lay_eggs"))
	w.issue(Command.learn(0, 0, q.id, "test_heal"))
	w.issue(Command.cast(2, 0, [q.id] as Array[int], "test_nuke", foes[0]))
	w.issue(Command.cast(3, 0, [q.id] as Array[int], "test_lay_eggs", -1, H.at(2, 2), true))
	w.issue(Command.attack_move(4, 0, [q.id] as Array[int], H.at(8, 2), true))
	w.issue(Command.attack_move(0, 1, foes, H.at(0, 0)))
	var out: Array[int] = []
	for i in 300:
		w.step()
		if i % 50 == 0:
			out.append(w.state_hash())
	out.append(w.state_hash())
	return out


func test_hero_fight_is_deterministic() -> void:
	var a := _scenario_hash(5)
	check_eq(_scenario_hash(5), a, "same seed and commands, same hashes")
	check(a[0] != a[-1], "state actually changed")


## Hero level damage must reach the target through combat.gd's damage path
## (damage table, armor), not only abilities.attack_damage.
func test_level_damage_lands_through_combat() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	w.heroes.add_xp(q, 250)  # level 3: 20 + 2 * 4
	var foe := w.spawn_unit("ant_worker", 1, H.at(1.5, 0))
	foe.hp = 1000
	foe.speed = 0
	w.issue(Command.attack(0, 0, [q.id] as Array[int], foe.id))
	var ev := H.step_until(w, "damaged", 60)
	check_eq(ev.get("amount"), 28, "level 3 hit (worker armor 0, no damage table)")


## Attributes -> derived stats, all in heroes.stats(). Hunter (fixture):
## str 20 (+2), agi 10 (+2.5, primary), int 10 (+1); WC3 default rules.
func test_attributes_derive_stats() -> void:
	var w := H.hero_world()
	var u := w.spawn_unit("hero_test_hunter", 0, H.at(0, 0))
	var st = w.heroes.stats(u)
	check_eq([st.str_pts, st.agi_pts, st.int_pts], [20, 10, 10], "level 1 attributes")
	check_eq(w.max_hp(u), 100 + 20 * 25, "str: 25 hp each")
	check_eq(u.hp, 600, "spawns at full derived hp")
	check_eq(w.abilities.max_mana(u), 10 * 15, "int: 15 mana each")
	check_eq(w._armor(u), 3, "agi: 0.3 armor each")
	var dmg1: int = w.data.units["hero_test_hunter"].attack_damage
	check_eq(dmg1, 15, "level 1 baked into the unit: 5 + 10 primary agi")
	check_eq(w.data.units["hero_test_hunter"].hp, 600, "and its hp")
	check_eq(w.abilities.attack_damage(u, dmg1), 15, "no extra at level 1")
	check_eq(w.abilities.attack_cooldown(u, 20), 18, "agi: +10% attack speed")
	check_eq(st.hp_regen_milli, 50, "str: 0.05 hp/s each = 1 hp/s")
	check_eq(st.mana_regen_milli, 25, "int: 0.05 mana/s each")
	u.hp = 300
	w.heroes.add_xp(u, 700)  # level 5
	st = w.heroes.stats(u)
	check_eq([st.str_pts, st.agi_pts, st.int_pts], [28, 20, 14], "level 5 attributes")
	check_eq(w.max_hp(u), 800, "grows with strength")
	check_eq(u.hp, 500, "level-up adds the new hp to current hp")
	check_eq(w._armor(u), 6, "and armor with agility")
	check_eq(w.abilities.attack_cooldown(u, 20), 16, "+20% attack speed")
	check_eq(w.abilities.attack_damage(u, dmg1), 25, "primary damage grows: +1 per agi point")
	check_eq(st.speed_bonus, 4 * Fixed.speed_per_tick(0.2), "small move speed growth per level")


func test_mother_attributes_from_data() -> void:
	var data = load("res://sim/data_loader.gd").load_dir(load("res://sim/data_loader.gd").default_data_dir())
	var w := World.new(data, 1, 2)
	# Base attribute math: no day/night bias (the queen is diurnal, the matriarch nocturnal).
	w.configure_day_night({})
	var q := w.spawn_unit("hero_queen_ant", 0, Vector2i.ZERO)
	check_eq(w.heroes.stats(q).primary, "str", "queen is a strength hero")
	check_eq(w.max_hp(q), 650, "100 + 22 str * 25")
	check_eq(w.abilities.max_mana(q), 300, "30 + 18 int * 15")
	check_eq(w._armor(q), 3, "12 agi * 0.3")
	check_eq(w.abilities.attack_damage(q, data.units["hero_queen_ant"].attack_damage), 25, "3 + 22 primary")
	var m := w.spawn_unit("hero_matriarch_spider", 1, Vector2i(10000, 0))
	check_eq(w.heroes.stats(m).primary, "int", "matriarch is an intelligence caster")
	check_eq(w.max_hp(m), 575, "100 + 19 str * 25")
	check_eq(w.abilities.max_mana(m), 330, "22 int * 15")
	check_eq(w.abilities.attack_damage(m, data.units["hero_matriarch_spider"].attack_damage), 27, "5 + 22 primary")


## Hybrid evolution: at 5 the test queen becomes its hybrid form (own unit
## type: size, speed, attack range), gains +10 agi and a granted ability;
## at 10 the apex form; all instant, and revive keeps the form.
func test_forms_transform_at_levels() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var base_speed := q.speed
	w.heroes.add_xp(q, 450)  # level 4
	check_eq(q.type_id, QUEEN, "base form below 5")
	w.issue(Command.move(w.tick, 0, [q.id] as Array[int], H.at(30, 0)))
	w.step()
	var armor_before := w._armor(q)
	var hp_before := q.hp
	w.heroes.add_xp(q, 250)  # level 5
	check_eq(q.type_id, "hero_test_queen_hybrid", "hybrid at 5")
	check_eq(q.radius, Fixed.from_float(1.0), "bigger body")
	check_eq(q.speed, base_speed + Fixed.speed_per_tick(1.0), "speed bonus applies at once")
	check_eq(w.data.units[q.type_id].attack_range, Fixed.from_float(3.0), "attack range override")
	check(w._armor(q) >= armor_before + 3, "+10 agi adds 3 armor")
	check(q.hp > hp_before, "level-up hp gain lands with the form")
	check(w.abilities.abilities_of(q).has("test_stun"), "form grants an ability")
	check_eq(w.abilities.level_of(q, "test_stun"), 1, "granted at rank 1, no point spent")
	check_eq(w.heroes.record_of(q).points, 5, "points untouched by the grant")
	check_eq(q.order, Entity.Order.MOVE, "keeps its order through the transform")
	w.heroes.add_xp(q, 3000)  # level 10
	check_eq(q.type_id, "hero_test_queen_apex", "apex at 10")
	check(w.abilities.abilities_of(q).has("test_stun"), "earlier grants stay")
	check_eq(w.heroes.stats(q).agi_pts, 0, "form attributes are per form, not stacked")


func test_transform_event_and_revive_in_form() -> void:
	var w := H.hero_world()
	var altar := w.spawn_building("test_altar", 0, H.at(10, 10))
	var q := _queen(w)
	w.heroes.add_xp(q, 695)  # level 4; the kill (20 xp at 40% falloff = 8) reaches 700
	var victim := w.spawn_unit("ant_worker", 1, H.at(1.5, 0))
	victim.hp = 1
	w.issue(Command.attack(0, 0, [q.id] as Array[int], victim.id))
	var ev := H.step_until(w, "hero_transformed", 80)
	check_eq(ev.get("from_type"), QUEEN, "event: from")
	check_eq(ev.get("to_type"), "hero_test_queen_hybrid", "event: to")
	check_eq(ev.get("form"), "Test Hybrid", "event: form name")
	check_eq(ev.get("id"), q.id, "same entity transforms in place")
	_kill_hero(w, q)
	w.issue(Command.revive(w.tick, 0, altar.id, QUEEN))
	var back := H.step_until(w, "hero_revived", 600)
	var q2: Entity = w.get_entity(back.get("id", -1))
	check(q2 != null and q2.type_id == "hero_test_queen_hybrid", "revives in its current form")
	check(q2 != null and w.abilities.level_of(q2, "test_stun") == 1, "with the granted ability")
	check(w.data.units["hero_test_queen_hybrid"].has_tag("hero_form"), "form units are tagged")
	check(w.data.units["hero_test_queen_hybrid"].cost.is_empty(), "and cannot be bought")


func test_mother_forms_in_data() -> void:
	var DL = load("res://sim/data_loader.gd")
	var w := World.new(DL.load_dir(DL.default_data_dir()), 1, 2)
	var q := w.spawn_unit("hero_queen_ant", 0, Vector2i.ZERO)
	w.heroes.add_xp(q, 2000)
	check_eq(q.type_id, "hero_queen_ant_hybrid", "Winged Queen at 5")
	check(w.abilities.abilities_of(q).has("queen_wing_buffet"), "with Wing Buffet")
	w.heroes.add_xp(q, 10000)
	check_eq(q.type_id, "hero_queen_ant_apex", "Empress at 10")
	check(w.abilities.abilities_of(q).has("queen_empress_roar"), "with Empress Roar")
	var m := w.spawn_unit("hero_matriarch_spider", 1, Vector2i(20000, 0))
	w.heroes.add_xp(m, 2000)
	check_eq(m.type_id, "hero_matriarch_spider_hybrid", "Silk Matriarch at 5")
	check_eq(w.data.units[m.type_id].attack_range, Fixed.from_float(5.0), "longer reach")
	w.heroes.add_xp(m, 10000)
	check_eq(m.type_id, "hero_matriarch_spider_apex", "Brood Mother at 10")
	check(w.data.units[m.type_id].splash_radius > 0, "apex bolts splash")


## Unlock table (fixture): 2 ability test_splash, 3 aura +4 and revive -50%,
## 4 choice (test_toggle | test_venom) and mutations +100%, 6 item slot.
func test_unlocks_grant_on_level_up() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	check(not w.abilities.abilities_of(q).has("test_splash"), "locked at level 1")
	check(not w.abilities.cast_error(q, "test_splash", null).is_empty(), "cannot cast a locked unlock")
	check_eq(w.heroes.unlock_level(q, "test_splash"), 2, "the bar can say when it unlocks")
	check(w.heroes.bar_order(q).has("test_splash"), "locked entries keep their bar slot")
	var victim := w.spawn_unit("ant_worker", 1, H.at(1.5, 0))
	victim.hp = 1
	w.heroes.add_xp(q, 95)
	w.issue(Command.attack(0, 0, [q.id] as Array[int], victim.id))
	var ev := H.step_until(w, "hero_level_up", 80)
	check_eq(ev.get("level"), 2, "level 2")
	check_eq(ev.get("unlocks"), [{"kind": "ability", "name": "test_splash"}], "event lists what unlocked")
	check(w.abilities.abilities_of(q).has("test_splash"), "unlocked ability owned")
	check_eq(w.abilities.level_of(q, "test_splash"), 1, "at rank 1")
	check_eq(w.heroes.record_of(q).points, 2, "unlocks cost no skill points")
	foe.alive = false


func test_unlock_aura_radius_and_revive_discount() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var ally := w.spawn_unit("ant_soldier", 0, H.at(8, 0))
	w.step()
	check_eq(w._armor(ally), 2, "8 away: outside the 6 radius aura")
	w.heroes.add_xp(q, 250)  # level 3: +4 radius
	w.step()
	check_eq(w._armor(ally) > 2, true, "inside the wider aura")
	var r = w.heroes.record_of(q)
	# 50% + 10% per level above 1 = 70%, halved by the unlock; time 5 + 2 s, halved.
	check_eq(w.heroes.revive_cost(r), {"food": 35, "minerals": 70}, "revive cost cut")
	check_eq(w.heroes.revive_ticks(r), 70, "revive time cut")


func test_unlock_choice_is_free_and_final() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	w.heroes.add_xp(q, 250)  # level 3
	check_eq(w.heroes.learn_error(q, "test_toggle"), "unlocks at level 4", "choice not open yet")
	w.heroes.add_xp(q, 200)  # level 4
	var points: int = w.heroes.record_of(q).points
	w.issue(Command.learn(w.tick, 0, q.id, "test_toggle"))
	w.step()
	check(w.abilities.abilities_of(q).has("test_toggle"), "picked option owned")
	check(not w.abilities.abilities_of(q).has("test_venom"), "the other is not")
	check_eq(w.heroes.record_of(q).points, points, "free")
	check_eq(w.heroes.learn_error(q, "test_venom"), "already chosen", "final")
	check(w.heroes.bar_order(q).has("test_venom"), "still shown (greyed) on the bar")


func _mutation_ticks(with_hero: bool) -> int:
	var w := H.hero_world()
	var forge := w.spawn_building("chitin_forge", 0, H.at(5, 0))
	if with_hero:
		var q := _queen(w)
		w.heroes.add_xp(q, 450)  # level 4: mutations +100% within 10
	var worker := w.spawn_unit("ant_worker", 0, H.at(5, 3))
	w.issue(Command.mutate(0, 0, worker.id, forge.id))
	var start := H.run_until_event(w, "mutation_started", 200)
	var done := H.run_until_event(w, "mutated", 2000)
	return done - start


func test_unlock_mutation_speed() -> void:
	var plain := _mutation_ticks(false)
	var fast := _mutation_ticks(true)
	check(plain > 0 and fast > 0, "both mutate (%d, %d)" % [plain, fast])
	check(absi(fast * 2 - plain) <= 2, "+100%% near the hero: about half the time (%d vs %d)" % [fast, plain])


func test_unlock_item_slot_and_path() -> void:
	var w := H.hero_world()
	var q := _queen(w)
	var r = w.heroes.record_of(q)
	check_eq(w.heroes.item_slots(r), 0, "no slots at 1")
	w.heroes.add_xp(q, 1000)  # level 6
	check_eq(w.heroes.item_slots(r), 1, "item slot at 6")
	var path: Array[Dictionary] = w.heroes.unlock_path(q)
	check_eq(path[0]["level"], 2, "path sorted by level")
	check(path.any(func(u: Dictionary) -> bool: return u["kind"] == "form" and u["level"] == 5 and u["unlocked"]),
		"forms listed in the path")
	check(path.any(func(u: Dictionary) -> bool: return u["kind"] == "form" and u["level"] == 10 and not u["unlocked"]),
		"locked ones flagged")
