## Healing on the shipped data: healer kinds and tier gates per race, and
## the worker heal staying weaker than each race's healer.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")


## The tier a mutation opens at: its building's tier, or a mutation tower
## tier it needs researched (`<tower>_tier_<n>`).
func _gate_tier(data, m) -> int:
	var tier: int = data.buildings[m.building].tier
	for r: String in m.requires_research:
		var at := r.rfind("_tier_")
		if at >= 0:
			tier = maxi(tier, int(r.substr(at + 6)))
	return tier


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
		check(m != null and _gate_tier(data, m) == expect[id][1], "%s gated at tier %d" % [id, expect[id][1]])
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
