## Hero attributes, hybrid forms (with Ascension on the shipped data) and
## level unlocks; levels, XP, auras and revive: test_heroes.gd.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

const QUEEN := "hero_test_queen"


func _queen(w: World, pos := Vector2(0, 0), owner := 0) -> Entity:
	return w.spawn_unit(QUEEN, owner, H.at(pos.x, pos.y))


func _kill_hero(w: World, q: Entity) -> void:
	q.hp = 1
	var foe := w.spawn_unit("ant_soldier", 1, H.at(Fixed.to_float(q.position.x) + 1, Fixed.to_float(q.position.y)))
	w.issue(Command.attack(w.tick, 1, [foe.id] as Array[int], q.id))
	H.step_until(w, "hero_died")
	foe.alive = false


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
	# Forms need the hero building's Ascension research (heroes.gd ASCENSION).
	for p in 2:
		w.complete_research(p, "hero_ascension_1")
		w.complete_research(p, "hero_ascension_2")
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
