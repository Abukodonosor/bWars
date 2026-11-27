## Healing: instant + over time, heal zones, autocast threshold and priority,
## self heal, no overheal, energy that refills only at rest, building repair,
## and the anti-sustain rules (fatigue, recently damaged).
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")


func _ids(e: Entity) -> Array[int]:
	return [e.id] as Array[int]


## A world with the anti-sustain rules off, so heal numbers are exact.
func _plain_world() -> World:
	var w := H.hero_world()
	w.data.healing.fatigue_per_100hp_milli = 0
	w.data.healing.recent_damage_pct = 100
	return w


func _nurse(w: World, at := Vector2(0, 0)) -> Entity:
	var n := w.spawn_unit("test_nurse", 0, H.at(at.x, at.y))
	n.ability_state.autocast.clear()
	return n


func test_heal_now_and_over_time() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	var ally := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	ally.hp = 50
	w.issue(Command.cast(0, 0, _ids(n), "test_heal_spit", ally.id))
	var ev := H.step_until(w, "heal_spit", 10)
	check_eq([ev.get("source"), ev.get("target"), ev.get("amount")], [n.id, ally.id, 40], "heal_spit event: 20 now + 5/s x 4 s")
	check_eq(ally.hp, 70, "20 at once")
	w.run(80)
	check_eq(ally.hp, 90, "plus 5 per second for 4 seconds")
	w.run(40)
	check_eq(ally.hp, 90, "and then it stops")


func test_no_overheal() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	var ally := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	ally.hp = 115
	w.issue(Command.cast(0, 0, _ids(n), "test_heal_spit", ally.id))
	var healed := 0
	for i in 100:
		w.step()
		for e in H.events_of(w, "healed"):
			healed += int(e["amount"])
	check_eq(ally.hp, 120, "capped at max hp")
	check_eq(healed, 5, "healed events count only what was restored")


func test_self_heal_by_autocast() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	n.ability_state.autocast.append("test_heal_spit")
	n.hp = 50
	H.step_until(w, "heal_spit", 5)
	check(n.hp >= 70, "an idle nurse heals itself")


func test_autocast_threshold_and_priority() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	n.ability_state.autocast.append("test_heal_spit")
	var scratched := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	scratched.hp = 90  # 75%: above the 70% threshold
	w.run(5)
	check(H.events_of(w, "heal_spit").is_empty() and scratched.hp == 90, "not wasted on light wounds")
	var hurt := w.spawn_unit("ant_soldier", 0, H.at(-2, 0))
	hurt.hp = 30  # 25%
	var hero := w.spawn_unit("hero_test_queen", 0, H.at(0, 2))
	hero.hp = 340  # 68% of 500: hurt less than the soldier, but a hero (one heal lifts it over 70%)
	var ev := H.step_until(w, "heal_spit", 5)
	check_eq(ev.get("target"), hero.id, "heroes first")
	n.ability_state.cooldowns.clear()
	ev = H.step_until(w, "heal_spit", 5)
	check_eq(ev.get("target"), hurt.id, "then the most wounded")


func test_autocast_does_not_interrupt_gathering() -> void:
	var w := _plain_world()
	w.spawn_building("ant_hive", 0, H.at(-6, 0))
	var node := w.spawn_resource("food", 500, H.at(4, 0))
	var n := _nurse(w)
	n.ability_state.autocast.append("test_heal_spit")
	var ally := w.spawn_unit("ant_soldier", 0, H.at(1, 1))
	ally.hp = 20
	w.issue(Command.gather(0, 0, _ids(n), node.id))
	w.run(30)
	check_eq(n.order, Entity.Order.GATHER, "still gathering")
	check_eq(ally.hp, 20, "no autocast while gathering")
	w.issue(Command.cast(w.tick, 0, _ids(n), "test_heal_spit", ally.id))
	H.step_until(w, "heal_spit", 40)
	check(ally.hp > 20, "a direct order still heals")


func test_energy_refills_only_at_rest() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	var ally := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	ally.hp = 10
	check_eq(w.abilities.mana(n), 30, "full energy")
	for i in 3:
		n.ability_state.cooldowns.clear()
		w.issue(Command.cast(w.tick, 0, _ids(n), "test_heal_spit", ally.id))
		w.step()
	check_eq(w.abilities.mana(n), 0, "three spits drain 30 energy")
	n.ability_state.cooldowns.clear()
	w.issue(Command.cast(w.tick, 0, _ids(n), "test_heal_spit", ally.id))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "not enough mana"), "empty")
	w.issue(Command.move(w.tick, 0, _ids(n), H.at(-40, 0)))
	w.run(40)
	check_eq(w.abilities.mana(n), 0, "no refill while walking")
	w.issue(Command.stop(w.tick, 0, _ids(n)))
	w.run(41)
	check_eq(w.abilities.mana(n), 4, "2 per second once idle")


func test_repair_building() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	var hive := w.spawn_building("ant_hive", 0, H.at(5, 0))
	hive.hp = 1000
	w.issue(Command.cast(0, 0, _ids(n), "test_heal_spit", hive.id))
	H.step_until(w, "heal_spit", 40)
	check_eq(hive.hp, 1020, "spit repairs an own building")
	var enemy_hive := w.spawn_building("ant_hive", 1, H.at(5, 12))
	enemy_hive.hp = 1000
	n.ability_state.cooldowns.clear()
	w.issue(Command.cast(w.tick, 0, _ids(n), "test_heal_spit", enemy_hive.id))
	w.step()
	check(H.events_of(w, "rejected").any(func(e) -> bool: return e["reason"] == "invalid target"), "never an enemy's")


func test_heal_zone_pulses_allies_inside() -> void:
	var w := _plain_world()
	var n := _nurse(w)
	var inside := w.spawn_unit("ant_soldier", 0, H.at(5, 1))
	var outside := w.spawn_unit("ant_soldier", 0, H.at(5, 6))
	var enemy := w.spawn_unit("ant_soldier", 1, H.at(5, -1))
	for u: Entity in [inside, outside, enemy]:
		u.hp = 50
		u.speed = 0
	enemy.attack_cooldown = 100000
	w.issue(Command.cast(0, 0, _ids(n), "test_heal_zone", -1, H.at(5, 0)))
	H.step_until(w, "heal_pulse", 10)
	var pulses := 0
	var enemy_heals := 0
	for i in 100:
		w.step()
		pulses += H.events_of(w, "heal_pulse").size()
		enemy_heals += H.events_of(w, "healed").filter(func(e) -> bool: return e["id"] == enemy.id).size()
	check_eq(pulses, 4, "one pulse per second for 4 seconds")
	check_eq(inside.hp, 90, "10 per pulse inside")
	check_eq(outside.hp, 50, "nothing outside the radius")
	check_eq(enemy_heals, 0, "enemies are never healed")


func test_fatigue_and_recent_damage() -> void:
	var w := H.hero_world()  # shipped defaults: 15% per 100 hp, max 60%, recent damage 70%
	var n := _nurse(w)
	var tank := w.spawn_unit("ant_soldier", 0, H.at(2, 0))
	tank.hp = 10
	check_eq(w.abilities.heal(n, tank, 100, "t"), 100, "fresh target: full heal")
	check_eq(w.abilities.heal(n, tank, 100, "t") < 100, true, "the same target right after: less")
	tank.hp = 10
	w.abilities._fatigue.clear()
	w.abilities._last_hit[tank.id] = w.tick
	check_eq(w.abilities.heal(n, tank, 100, "t"), 70, "recently damaged: 70%")
	w.abilities._last_hit.clear()
	w.abilities._fatigue[tank.id] = 1000000
	check_eq(w.abilities.heal(n, tank, 100, "t"), 40, "fatigue caps at 60%: heals never stop entirely")
	w.run(200)
	check(not w.abilities._fatigue.has(tank.id), "fatigue wears off")


func test_healing_is_deterministic() -> void:
	var hashes: Array[int] = []
	for k in 2:
		var w := H.hero_world(3)
		var n := w.spawn_unit("test_nurse", 0, H.at(0, 0))
		for i in 4:
			w.spawn_unit("ant_soldier", 0, H.at(1 + i, 1)).hp = 30 + i * 10
		var foe := w.spawn_unit("ant_soldier", 1, H.at(3, 3))
		w.issue(Command.cast(2, 0, [n.id] as Array[int], "test_heal_zone", -1, H.at(2, 1)))
		w.run(300)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same healing")


## Shipped data: every implemented faction has a single-target healer (T1
## building) and an area healer (T2 building), both mutated from its worker;
## ant workers spit-heal with energy.
func test_shipped_healers() -> void:
	var DL = load("res://sim/data_loader.gd")
	var data = DL.load_dir(DL.default_data_dir())
	check(data.is_valid(), "data valid: %s" % [data.errors])
	var expect := {"ant_nurse": ["ant_worker", 1, "ant_nurse_spit"], "ant_jelly_carrier": ["ant_worker", 2, "ant_jelly_pulse"],
		"spider_silk_healer": ["spider_spiderling", 1, "spider_silk_wrap"],
		"spider_cocoon_tender": ["spider_spiderling", 2, "spider_regen_cocoon"]}
	for id: String in expect:
		var u = data.units.get(id)
		check(u != null and u.has_tag("healer"), "%s is a healer" % id)
		# Every unit can attack (user rule), but a healer only weakly: below a worker's bite.
		var bite: int = data.units["ant_worker"].attack_damage
		check(u != null and u.attack_damage > 0 and u.attack_damage < bite,
			"%s has a weak attack (%d, worker %d)" % [id, u.attack_damage if u != null else -1, bite])
		var m = null
		for mm in data.mutations.values():
			if mm.to_unit == id:
				m = mm
		check(m != null and m.from_unit == expect[id][0], "%s mutates from the worker" % id)
		check(m != null and data.buildings[m.building].tier == expect[id][1], "%s gated at tier %d" % [id, expect[id][1]])
		check(u != null and u.abilities.has(expect[id][2]), "%s has %s" % [id, expect[id][2]])
	var single = data.abilities["ant_nurse_spit"]
	var area = data.abilities["ant_jelly_pulse"]
	check(single.needs_unit() and area.radius > 0, "one single-target, one area heal")
	var worker = data.units["ant_worker"]
	check(worker.energy and worker.mana > 0 and worker.abilities.has("ant_healing_spit"), "workers heal with energy")
	check_eq(data.abilities["ant_healing_spit"].hotkey, "E", "Healing Spit on E")
	var w := World.new(data, 1, 2)
	var nurse := w.spawn_unit("ant_nurse", 0, Vector2i.ZERO)
	var soldier := w.spawn_unit("ant_soldier", 0, Vector2i(2000, 0))
	soldier.hp = 100
	H.step_until(w, "heal_spit", 10)
	check(soldier.hp >= 145, "a real Nurse autocast-heals a wounded soldier (%d)" % soldier.hp)
	check(w.abilities.mana(nurse) < 160, "spending mana")


## Every species keeps both healer kinds: Yellow Ants lose the Caste Chamber,
## so they mutate the Jelly Carrier at their Tunnel Network instead.
func test_every_species_has_both_healer_kinds() -> void:
	var DL = load("res://sim/data_loader.gd")
	var data = DL.load_dir(DL.default_data_dir())
	for sp: Array in [["ants", ""], ["ants", "red_ants"], ["ants", "yellow_ants"], ["spiders", ""]]:
		var kinds := {}
		for m in data.mutations.values():
			var u = data.units[m.to_unit]
			if not u.has_tag("healer") or u.faction != sp[0]:
				continue
			if not data.available_to_species(m.id, sp[1]) or not data.available_to_species(m.building, sp[1]):
				continue
			for ab: String in u.abilities:
				kinds["area" if data.abilities[ab].radius > 0 else "single"] = true
		check(kinds.has("single") and kinds.has("area"), "%s %s has single and area healers (%s)" % [sp[0], sp[1], kinds.keys()])


## Total healing one cast plans (instant + over time), in whole HP.
func _cast_total(a) -> int:
	var total := 0
	for f in a.effects:
		if f.type == "heal":
			total += f.amount
		elif f.type == "hot":
			total += f.dps_milli_per_tick * f.duration_ticks / 1000
	return total


## [burst, sustained] in milli-HP per tick: on cooldown, and mana/energy bound.
func _hps(a, u) -> Array[int]:
	var total := _cast_total(a) * 1000
	return [total / maxi(a.cooldown_ticks, 1), total * u.mana_regen_milli / maxi(a.mana * 1000, 1)]


## The worker-heal pattern (docs/HEALING.md), checked for every faction in
## data so new packs (centipedes) inherit the rule: the worker heals with
## energy and autocast, can repair, and heals 40-60% of what its faction's
## single-target healer does, on cooldown and on mana.
func test_every_worker_heals_weaker_than_its_healer() -> void:
	var DL = load("res://sim/data_loader.gd")
	var data = DL.load_dir(DL.default_data_dir())
	for f in data.factions.values():
		var worker = data.units[f.worker]
		var heal = null
		for ab: String in worker.abilities:
			var a = data.abilities[ab]
			if a.effects.any(func(e) -> bool: return e.type == "heal" or e.type == "hot"):
				heal = a
		check(heal != null, "%s workers can heal" % f.id)
		if heal == null:
			continue
		check(worker.energy and worker.mana > 0, "%s worker heal runs on energy" % f.id)
		check(heal.autocast and heal.needs_unit() and heal.target_filter.has("structure"),
			"%s worker heal: single target, autocast, can repair" % f.id)
		var nurse = null
		for u in data.units.values():
			if u.faction == f.id and u.has_tag("healer"):
				for ab: String in u.abilities:
					if data.abilities[ab].needs_unit():
						nurse = [u, data.abilities[ab]]
		check(nurse != null, "%s has a single-target healer to compare with" % f.id)
		if nurse == null:
			continue
		var w_hps := _hps(heal, worker)
		var n_hps := _hps(nurse[1], nurse[0])
		for i in 2:
			var pct: int = w_hps[i] * 100 / maxi(n_hps[i], 1)
			check(pct >= 40 and pct <= 60, "%s worker %s HPS is %d%% of %s (want 40-60%%)" % [
				f.id, ["burst", "sustained"][i], pct, nurse[0].id])


func test_spiderlings_patch_idle_not_while_gathering() -> void:
	var DL = load("res://sim/data_loader.gd")
	var w := World.new(DL.load_dir(DL.default_data_dir()), 1, 2)
	w.spawn_building("spider_nest", 0, H.at(-8, 0))
	var node := w.spawn_resource("food", 500, H.at(6, 0))
	var gatherer := w.spawn_unit("spider_spiderling", 0, H.at(0, 3))
	var fighter := w.spawn_unit("spider_weaver", 0, H.at(1, 2))
	fighter.hp = 60
	w.issue(Command.gather(0, 0, _ids(gatherer), node.id))
	w.run(40)
	check(H.events_of(w, "heal_spit").is_empty() and fighter.hp == 60, "a gathering spiderling keeps gathering")
	var idle := w.spawn_unit("spider_spiderling", 0, H.at(2, 2))
	var ev := H.step_until(w, "heal_spit", 10)
	check_eq([ev.get("source"), ev.get("target")], [idle.id, fighter.id], "an idle spiderling silk-patches the fighter")
	w.run(160)
	check(fighter.hp >= 95, "40 HP over 8 s (%d)" % fighter.hp)
