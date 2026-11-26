## Ability system: casting with windup and cancel, mana and cooldowns, level
## scaling, eggs, summons, channelling, buffs and stacking, stun/knockback,
## passives, toggles, autocast, shift-queued casts.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")

const QUEEN := "hero_test_queen"


## A queen with `ranks` learned (ability -> rank) at the level that allows them.
func _queen(w: World, ranks: Dictionary = {}, level_xp: int = 1000) -> Entity:
	var q := w.spawn_unit(QUEEN, 0, H.at(0, 0))
	w.heroes.add_xp(q, level_xp)
	var r = w.heroes.record_of(q)
	r.points = 99
	for ab: String in ranks:
		for i in ranks[ab]:
			w.heroes.learn(q, ab)
	return q


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


func _rejected(w: World, reason: String) -> bool:
	return H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == reason)


func test_unit_target_cast_windup_mana_cooldown() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 1})
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	foe.speed = 0
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", foe.id))
	var started := H.step_until(w, "cast_started")
	check(not started.is_empty(), "windup starts in range")
	var t0 := w.tick
	var cast := H.step_until(w, "ability_cast")
	check_eq(w.tick - t0, 20, "1 s windup")
	check_eq(foe.hp, 120 - 50, "50 spell damage ignores armor")
	check_eq(cast.get("level"), 1, "rank in the event")
	check_eq(w.abilities.cooldown_left(q, "test_nuke"), 160 - 1, "8 s cooldown started (one tick ran)")
	check_eq(q.order, Entity.Order.IDLE, "order done")
	w.issue(Command.cast(w.tick, 0, _ids(q), "test_nuke", foe.id))
	w.step()
	check(_rejected(w, "ability is on cooldown"), "rejected while cooling down")


func test_mana_spent_and_regen() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 1}, 0)
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	check_eq(w.abilities.mana(q), 200, "full")
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", foe.id))
	H.step_until(w, "ability_cast")
	# 21 ticks of regen at 1/s happened; 40 spent at the effect point (mana was capped at 200 until then).
	check_eq(w.abilities.mana(q), 160, "40 mana spent")
	w.run(20)
	check_eq(w.abilities.mana(q), 161, "1 mana per second")
	q.ability_state.mana_milli = 10_000
	q.ability_state.cooldowns.clear()
	w.issue(Command.cast(w.tick, 0, _ids(q), "test_nuke", foe.id))
	w.step()
	check(_rejected(w, "not enough mana"), "10 < 40 mana")


func test_rank_scaling() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 2})
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	var mana_before := w.abilities.mana(q)
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", foe.id))
	H.step_until(w, "ability_cast")
	check_eq(foe.hp, 120 - 75, "50 + 25 per rank")
	check(mana_before - w.abilities.mana(q) >= 49, "40 + 10 per rank (minus a tick of regen)")
	check_eq(w.abilities.cooldown_total(q, "test_nuke"), 140, "8 s - 1 s per rank")


func test_move_during_windup_cancels_for_free() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 1})
	var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 0))
	foe.speed = 0
	var mana_before := q.ability_state.mana_milli
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", foe.id))
	H.step_until(w, "cast_started")
	w.run(10)
	w.issue(Command.move(w.tick, 0, _ids(q), H.at(-5, 0)))
	var ev := H.step_until(w, "cast_cancelled", 2)
	check(not ev.is_empty(), "move cancels the windup")
	check_eq(foe.hp, 120, "no damage")
	check_eq(w.abilities.cooldown_left(q, "test_nuke"), 0, "no cooldown")
	check(q.ability_state.mana_milli >= mana_before, "no mana spent")
	check_eq(q.order, Entity.Order.MOVE, "now moving")
	w.run(40)
	check(H.events_of(w, "ability_cast").is_empty(), "never fires later")


func test_walks_into_range_then_casts() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 1})
	var foe := w.spawn_unit("ant_soldier", 1, H.at(15, 0))
	foe.speed = 0
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", foe.id))
	H.step_until(w, "cast_started")
	var d := Fixed.dist(q.position, foe.position)
	check(d <= Fixed.from_float(5.0) + q.radius + foe.radius, "inside cast range")
	check(d > Fixed.from_float(4.5), "stopped at range, did not walk to melee")


func test_shift_queued_cast_runs_after_move() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_nuke": 1})
	var foe := w.spawn_unit("ant_soldier", 1, H.at(4, 8))
	foe.speed = 0
	w.issue(Command.move(0, 0, _ids(q), H.at(0, 8)))
	w.issue(Command.cast(0, 0, _ids(q), "test_nuke", foe.id, Vector2i.ZERO, true))
	w.step()
	check_eq(q.order, Entity.Order.MOVE, "moves first")
	check_eq(q.queue.size(), 1, "cast queued")
	var ev := H.step_until(w, "ability_cast")
	check(not ev.is_empty(), "then casts")
	check_eq(q.position, H.at(0, 8), "from the waypoint")


func test_eggs_hatch_and_expire() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_lay_eggs": 1})
	var food: int = w.players[0]["food"]
	w.issue(Command.cast(0, 0, _ids(q), "test_lay_eggs", -1, H.at(3, 0)))
	H.step_until(w, "ability_cast")
	check_eq(w.players[0]["food"], food - 20, "eggs cost food")
	check_eq(w.abilities.eggs.size(), 2, "two eggs laid")
	check_eq(H.events_of(w, "egg_laid").size(), 2, "events")
	var hatched := 0
	for i in 41:
		w.step()
		hatched += H.events_of(w, "egg_hatched").size()
	check_eq(hatched, 2, "both hatch after 2 s")
	check_eq(H.ids_of(w, 0, "test_brood").size(), 2, "two broodlings")
	w.run(200)
	check_eq(H.ids_of(w, 0, "test_brood").size(), 0, "broodlings expire after 10 s")


func test_rank_three_eggs_include_a_worker() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_lay_eggs": 3})
	w.issue(Command.cast(0, 0, _ids(q), "test_lay_eggs", -1, H.at(3, 0)))
	H.step_until(w, "ability_cast")
	check_eq(w.abilities.eggs.size(), 5, "4 brood + 1 worker egg")
	w.run(80)
	check_eq(H.ids_of(w, 0, "test_brood").size(), 4, "2 + 1 per rank")
	check_eq(H.ids_of(w, 0, "ant_worker").size(), 1, "free worker")
	w.run(400)
	check_eq(H.ids_of(w, 0, "ant_worker").size(), 1, "the worker stays")


func test_channel_summons_and_move_interrupts() -> void:
	var w := H.hero_world()
	var q := _queen(w, {"test_ult": 1})
	var ally := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	w.issue(Command.cast(0, 0, _ids(q), "test_ult", -1))
	H.step_until(w, "ability_cast")
	check_eq(w.abilities.attack_cooldown(ally, 24), 16, "+50% attack speed buff on allies")
	H.step_until(w, "channel_finished")
	check_eq(H.ids_of(w, 0, "test_brood").size(), 4, "2 per second for 2 s")
	# Again, interrupted after the first pulse.
	q.ability_state.cooldowns.clear()
	q.ability_state.mana_milli = 300_000
	w.issue(Command.cast(w.tick, 0, _ids(q), "test_ult", -1))
	H.step_until(w, "channel_tick")
	w.issue(Command.move(w.tick, 0, _ids(q), H.at(-3, 0)))
	check(not H.step_until(w, "channel_interrupted", 2).is_empty(), "move interrupts the channel")
	check_eq(H.ids_of(w, 0, "test_brood").size(), 6, "only one more pulse")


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
