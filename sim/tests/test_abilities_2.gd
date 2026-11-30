## Ability system, part 2: buffs and stacking, stun/knockback, passives,
## toggles, autocast and the real data.
extends "test_abilities_base.gd"


func test_slow_refreshes_and_restores_speed() -> void:
	var w := H.hero_world()
	var c := w.spawn_unit("test_caster", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_soldier", 1, H.at(4, 0))
	foe.hp = 1000
	var base := foe.speed
	w.issue(Command.cast(0, 0, _ids(c), "test_splash", -1, foe.position))
	H.step_until(w, "ability_cast")
	check_eq(foe.speed, base / 2, "slowed to 50%")
	check_eq(foe.hp, 1000 - 30, "splash damage")
	c.ability_state.cooldowns.clear()
	w.issue(Command.cast(w.tick, 0, _ids(c), "test_splash", -1, foe.position))
	H.step_until(w, "ability_cast")
	check_eq(foe.ability_state.buffs.filter(func(b) -> bool: return b.stat == "speed").size(), 1,
		"same slow refreshes, does not stack")
	check_eq(foe.speed, base / 2, "still 50%, not 25%")
	w.run(61)
	check_eq(foe.speed, base, "speed restored exactly after 3 s")


func test_stun_and_knockback() -> void:
	var w := H.hero_world()
	var c := w.spawn_unit("test_caster", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	w.issue(Command.move(0, 1, _ids(foe), H.at(3, 20)))
	w.issue(Command.cast(0, 0, _ids(c), "test_stun", foe.id))
	H.step_until(w, "ability_cast")
	check(w.abilities.is_stunned(foe), "stunned")
	check(foe.position.x >= H.at(4.9, 0).x, "knocked 2 units away from the caster")
	var at := foe.position
	w.run(10)
	check_eq(foe.position, at, "cannot move while stunned")
	w.run(15)
	check(foe.position != at, "moves again after 1 s")


func test_stun_interrupts_enemy_cast() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 1})
	var c := w.spawn_unit("test_caster", 1, H.at(0, 4))
	var victim := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", victim.id))
	H.step_until(w, "cast_started")
	w.issue(Command.cast(w.tick, 1, _ids(c), "test_stun", q.id))
	check(not H.step_until(w, "cast_cancelled", 5).is_empty(), "stun cancels the windup")


func test_on_attack_passive_poisons() -> void:
	var w := H.hero_world()
	var c := w.spawn_unit("test_caster", 0, H.at(0, 0))
	c.ability_state.autocast.clear()
	var foe := w.spawn_unit("ant_worker", 1, H.at(3, 0))
	foe.speed = 0
	w.issue(Command.attack(0, 0, _ids(c), foe.id))
	# Range 4 is a ranged attack: the poison rides on the projectile's hit.
	H.step_until(w, "damaged")
	check_eq(foe.hp, 40 - 6, "the hit")
	check(foe.ability_state != null and foe.ability_state.has_buff_type("dot"), "venom applied")
	c.attack_cooldown = 1000
	w.run(20)
	check_eq(foe.hp, 40 - 6 - 10, "10 dps over the next second")


func test_toggle_keeps_order_and_holds_buff() -> void:
	var w := H.hero_world()
	var c := w.spawn_unit("test_caster", 0, H.at(0, 0))
	w.issue(Command.move(0, 0, _ids(c), H.at(20, 0)))
	w.issue(Command.cast(1, 0, _ids(c), "test_toggle"))
	w.run(3)
	check(w.abilities.toggled_on(c, "test_toggle"), "on")
	check_eq(c.order, Entity.Order.MOVE, "still moving")
	check_eq(w._armor(c), 5, "+5 armor while on")
	check_eq(w.abilities.mana(c), 90, "10 mana")
	w.run(100)
	check_eq(w._armor(c), 5, "no duration: held")
	w.issue(Command.cast(w.tick, 0, _ids(c), "test_toggle"))
	w.step()
	check(not w.abilities.toggled_on(c, "test_toggle"), "off")
	check_eq(w._armor(c), 0, "buff removed")


func test_autocast_heal_and_switch() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_heal": 1})
	var ally := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	ally.hp = 50
	w.run(5)
	check_eq(ally.hp, 50, "autocast is off by default for hero abilities")
	w.issue(Command.autocast(w.tick, 0, _ids(q), "test_heal", true))
	w.run(2)
	check_eq(ally.hp, 110, "autocast heals 60")
	ally.hp = 110
	q.ability_state.cooldowns.clear()
	w.run(2)
	check_eq(ally.hp, 110, "missing < 25%: not worth a heal")
	ally.hp = 30
	w.abilities._fatigue.clear()  # fatigue has its own test; this one is about autocast
	w.run(2)
	check(ally.hp >= 90 and ally.hp <= 91, "60 heal when badly hurt (plus aura regen): %d" % ally.hp)
	w.issue(Command.autocast(w.tick, 0, _ids(q), "test_heal", false))
	w.step()
	q.ability_state.cooldowns.clear()
	ally.hp = 30
	w.run(3)
	check_eq(ally.hp, 30, "autocast switched off")


func test_unit_autocast_on_attack_target() -> void:
	var w := H.hero_world()
	var c := w.spawn_unit("test_caster", 0, H.at(0, 0))
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	foe.hp = 1000
	foe.speed = 0
	check(w.abilities.autocast_on(c, "test_splash"), "unit autocast on by default")
	w.issue(Command.attack(0, 0, _ids(c), foe.id))
	var ev := H.step_until(w, "ability_cast", 40)
	check_eq(ev.get("ability"), "test_splash", "fires at the attack target")


func test_real_data_loads_with_abilities() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "data valid: %s" % [data.errors])
	check(data.heroes.has("hero_queen_ant") and data.heroes.has("hero_matriarch_spider"), "both mothers")
	check(data.units["ant_spitter"].abilities.has("ant_spitter_acid_arc"), "spitter acid arc")
	check(data.units["ant_soldier"].abilities.has("ant_soldier_charge"), "soldier charge")
	check(data.abilities.has("bee_stinger_burst"), "bee stinger burst")
	var w := World.new(data, 1, 2)
	var q := w.spawn_unit("hero_queen_ant", 0, Vector2i.ZERO)
	check_eq(w.abilities.abilities_of(q), ["queen_lay_eggs", "queen_formic_spray", "queen_royal_jelly",
		"queen_swarm_call", "affinity_earth", "queen_colony_aura"] as Array[String], "queen bar (level 1 grants the earth affinity)")
