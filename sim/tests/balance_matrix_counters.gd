## Part 2 of the balance matrix (balance_matrix.gd extends this): counter
## relationships from the roster doc, with their scripted fights.
extends "balance_matrix_base.gd"


## Value margin of side 0 (its value left minus side 1's).
static func margin(r: Dictionary) -> float:
	return r.value[0] - r.value[1]


func counters(data: GameData) -> void:
	print("== counters")
	var b := 1200
	# 1. Melee beats siege: equal-cost melee reaches the catapults.
	for pair in [["ant_soldier", "ant_bombardier_beetle"], ["spider_wolf", "spider_silk_slinger"],
			["spider_wolf", "ant_bombardier_beetle"], ["ant_soldier", "spider_silk_slinger"]]:
		var r := RB.fight(data, RB.army(data, [[pair[0], 1.0]], b), RB.army(data, [[pair[1], 1.0]], b))
		expect(r.winner == 0, "melee %s beats siege %s" % pair)
	# 2. Ranged beats melee that it kites (and loses to it standing still).
	var kited := RB.fight(data, RB.army(data, [["spider_weaver", 1.0]], b), RB.army(data, [["ant_soldier", 1.0]], b),
		RB.Formation.LINE, RB.Formation.LINE, "", 2400, 7, [{"kite": true}, {}])
	expect(kited.winner == 0, "kiting Weavers beat Soldiers")
	var kited2 := RB.fight(data, RB.army(data, [["ant_spitter", 1.0]], b), RB.army(data, [["spider_trapdoor", 1.0]], b),
		RB.Formation.LINE, RB.Formation.LINE, "", 2400, 7, [{"kite": true}, {}])
	expect(kited2.winner == 0, "kiting Spitters beat Trapdoors")
	# 3. Siege beats buildings and static defense: catapults kill a tower from
	#    outside its range and lose nothing; the same money in melee loses units.
	for siege in ["ant_bombardier_beetle", "spider_silk_slinger"]:
		var siege_res := _vs_tower(data, siege, 2, "ant_spitter_mound")
		var melee_res := _vs_tower(data, "ant_soldier" if siege.begins_with("ant") else "spider_trapdoor",
			_count_like(data, siege, 2, "ant_soldier" if siege.begins_with("ant") else "spider_trapdoor"), "ant_spitter_mound")
		expect(siege_res.killed and siege_res.hp_lost == 0, "%s kills a Spitter Mound untouched (%s)" % [siege, siege_res])
		expect(melee_res.hp_lost > 0, "the same money in melee takes damage doing it (%s)" % [melee_res])
	# 4. Kamikaze beats clumps, not spread armies: an all-kamikaze army always
	#    dies, so it is judged on the value it destroys for its cost.
	for bomber in ["ant_burster", "spider_balloon_bomber"]:
		var target := "ant_soldier" if bomber == "spider_balloon_bomber" else "spider_trapdoor"
		var clump := RB.fight(data, RB.army(data, [[bomber, 1.0]], b), RB.army(data, [[target, 1.0]], b),
			RB.Formation.LINE, RB.Formation.CLUMP)
		var spread := RB.fight(data, RB.army(data, [[bomber, 1.0]], b), RB.army(data, [[target, 1.0]], b),
			RB.Formation.LINE, RB.Formation.SPREAD)
		var hit_clump: float = 1.0 - clump.value[1]
		var hit_spread: float = 1.0 - spread.value[1]
		expect(hit_clump >= 0.7, "%s destroys %d%% of a clumped %s army (at least 70%%)" % [bomber,
			roundi(hit_clump * 100.0), target])
		expect(hit_spread <= 0.5 and hit_spread < hit_clump - 0.2, "%s destroys only %d%% of the same army spread out (at most 50%%)" % [
			bomber, roundi(hit_spread * 100.0)])
	# 5. Traps punish chasing: the same army fights a chasing melee army better
	#    with its traps and pools laid in front of it than without them.
	for t in [["spider_snare_weaver", "spider_weaver", "yellow_runner", ["spider_lay_web_trap", "spider_lay_web_trap", "spider_lay_web_trap", "spider_lay_web_trap"]],
			["ant_resin_layer", "ant_spitter", "spider_trapdoor", ["ant_sticky_resin", "ant_acid_pool", "ant_sticky_resin"]]]:
		var laid := 0.0
		var bare := 0.0
		for budget in [800, 1200, 1600]:
			var own: Array = RB.army(data, [[t[1], 0.5], [t[0], 0.5]], budget)
			var enemy: Array = RB.army(data, [[t[2], 1.0]], budget)
			laid += margin(_trap_fight(data, own, enemy, t[0], t[3])) / 3.0
			bare += margin(_trap_fight(data, own, enemy, t[0], [])) / 3.0
		expect(laid > bare + 0.1, "%s's ground effects punish chasing %s (margin %.2f vs %.2f without)" % [
			t[0], t[2], laid, bare])
	# 6. Healers reward focus fire: a healer keeps its army alive against
	#    damage spread over the line, and ranged attackers that focus the
	#    healer first take that away.
	for h in [["ant_nurse", "ant_soldier", "spider_weaver"], ["spider_silk_healer", "spider_trapdoor", "ant_spitter"],
			["ant_jelly_carrier", "ant_soldier", "spider_weaver"], ["spider_cocoon_tender", "spider_trapdoor", "ant_spitter"]]:
		var spread := 0.0
		var focused := 0.0
		var worth := 0.0
		for budget in [800, 1200, 1600]:
			var healed: Array = RB.army(data, [[h[1], 0.75], [h[0], 0.25]], budget)
			var plain: Array = RB.army(data, [[h[1], 1.0]], budget)
			var enemy_army: Array = RB.army(data, [[h[2], 1.0]], budget)
			var m_spread := margin(RB.fight(data, healed, enemy_army))
			spread += m_spread / 3.0
			focused += margin(RB.fight(data, healed, enemy_army, RB.Formation.LINE, RB.Formation.LINE, "", 1600, 7,
				[{}, {"focus": h[0]}])) / 3.0
			worth += (m_spread - margin(RB.fight(data, plain, enemy_army))) / 3.0
		print("    %s: margin %.2f vs spread damage, %.2f when %s focus it; worth %.2f over the same money in %s" % [
			h[0], spread, focused, h[2], worth, h[1]])
		if (data.abilities[data.units[h[0]].abilities[0]] as GameData.AbilityDef).needs_unit():
			expect(focused < spread - 0.05, "focusing %s first beats spreading damage (%.2f < %.2f)" % [h[0], focused, spread])
		# Area healers pay off in big clumped fights; here they must at least
		# not be a clear loss against the same money in fighters.
		expect(worth > -0.25, "%s is worth its cost (%.2f over the same money in %s)" % [h[0], worth, h[1]])
	# 7. Air beats melee-only armies; anti-air beats air.
	var air_vs_melee := RB.fight(data, RB.army(data, [["ant_alate", 1.0]], b), RB.army(data, [["ant_soldier", 1.0]], b))
	expect(air_vs_melee.winner == 0, "Alates beat melee-only Soldiers")
	for a in [["ant_alate", "spider_weaver"], ["spider_balloon_bomber", "ant_spitter"], ["spider_balloon_bomber", "ant_alate"]]:
		var vs_aa := RB.fight(data, RB.army(data, [[a[0], 1.0]], b), RB.army(data, [[a[1], 1.0]], b))
		expect(vs_aa.winner == 1, "anti-air %s beats %s" % [a[1], a[0]])
	# 7b. Bees (docs/BEES.md): bee air beats melee-only armies; the archer
	#     lines (+60% vs air) beat bee air; bee anti-air beats other flyers.
	for c in [["bee_wasp_raider", "ant_soldier", 0], ["bee_wasp_raider", "spider_trapdoor", 0],
			["bee_wasp_raider", "ant_thorn_archer", 1], ["bee_wasp_raider", "spider_needle_spinner", 1],
			["bee_stinger_archer", "ant_thorn_archer", 1], ["bee_stinger_archer", "spider_balloon_bomber", 0],
			["bee_hornet", "ant_alate", 0]]:
		var rc := RB.fight(data, RB.army(data, [[c[0], 1.0]], b), RB.army(data, [[c[1], 1.0]], b))
		expect(rc.winner == c[2], "%s %s %s" % [c[0], "beats" if c[2] == 0 else "loses to", c[1]])
	# 9. Catapults are devastating but fair: equal-cost fast melee flankers and
	#    air wipe them out, while a clump holding its ground or creeping slowly
	#    is shelled from out of reach.
	for cat in ["ant_bombardier_beetle", "spider_silk_slinger"]:
		for hunter in ["yellow_runner", "spider_wolf", "ant_alate", "spider_balloon_bomber"]:
			var left := 0.0
			for budget in [800, 1200, 1600]:
				left += RB.fight(data, RB.army(data, [[cat, 1.0]], budget), RB.army(data, [[hunter, 1.0]], budget)).value[0] / 3.0
			expect(left <= 0.3, "%s loses to %s (%d%% of its value left on average)" % [cat, hunter, roundi(left * 100)])
		for prey in ["spider_weaver", "ant_spitter", "ant_major"]:
			var held := _hold_fight(data, RB.army(data, [[cat, 1.0]], b), RB.army(data, [[prey, 1.0]], b))
			expect(held.winner == 0 and held.value[0] >= 0.7, "%s shells a holding clump of %s (%d%% value left)" % [
				cat, prey, roundi(held.value[0] * 100)])
	# 10. Archers: rapid archers shoot down flyers; volleys punish clumps.
	# (Balloon Bombers are left out on purpose: a kamikaze is the counter to a
	# clump of light units, archers included; Spitters and Alates answer them.)
	for pair in [["spider_needle_spinner", "ant_alate"], ["ant_thorn_archer", "ant_alate"]]:
		var r := RB.fight(data, RB.army(data, [[pair[0], 1.0]], b), RB.army(data, [[pair[1], 1.0]], b))
		expect(r.value[1] <= 0.3 and r.value[0] >= 0.3, "rapid archer %s shoots down %s" % pair)
	for v in [["ant_thorn_volleyer", "spider_trapdoor"], ["spider_needle_storm", "ant_soldier"]]:
		# Damage in the first 5 s: the opening barrage plus a few arrows.
		var clump := _hold_fight(data, RB.army(data, [[v[0], 1.0]], b), RB.army(data, [[v[1], 1.0]], b),
			RB.Formation.CLUMP, Fixed.TICK_RATE * 5)
		var spread := _hold_fight(data, RB.army(data, [[v[0], 1.0]], b), RB.army(data, [[v[1], 1.0]], b),
			RB.Formation.SPREAD, Fixed.TICK_RATE * 5)
		expect(1.0 - clump.value[1] > (1.0 - spread.value[1]) + 0.05, "%s volleys hurt a clump more than a spread line (%d%% vs %d%% in 5 s)" % [
			v[0], roundi((1.0 - clump.value[1]) * 100), roundi((1.0 - spread.value[1]) * 100)])
	# 8. Charger and sniper roles: Wolves dive Spitting Spiders; Spitting
	#    Spiders pick off Bombardiers from range.
	var dive := RB.fight(data, RB.army(data, [["spider_wolf", 1.0]], b), RB.army(data, [["spider_spitting_sniper", 1.0]], b))
	expect(dive.winner == 0, "Wolf Spiders dive Spitting Spiders")
	var snipe := RB.fight(data, RB.army(data, [["spider_spitting_sniper", 1.0]], b), RB.army(data, [["ant_herald", 1.0]], b))
	expect(snipe.winner == 0, "Spitting Spiders pick off Heralds")


## Side 0 holds; each `trapper` first lays `casts` at points 2-3 in front of
## the line (none: its charges are emptied), then side 1 attack-moves in.
static func _trap_fight(data: GameData, own: Array, enemy: Array, trapper: String, casts: Array) -> Dictionary:
	var w = RB.World.new(data, 7, 2)
	var ids := RB.spawn_army(w, 0, own, RB.Formation.LINE)
	w.issue(Command.stop(0, 0, ids))
	var k := 0
	for id in ids:
		var u = w.get_entity(id)
		if u.type_id != trapper:
			continue
		u.ability_state.autocast.clear()
		if casts.is_empty():
			u.ability_state.mana_milli = 0
		for c in casts:
			var y := float(k % 5 - 2) * 1.6
			w.issue(Command.cast(0, 0, [id] as Array[int], c, -1,
				Vector2i(Fixed.from_float(2.0 + float(k % 2) * 1.2), Fixed.from_float(y)), true))
			k += 1
	RB.spawn_army(w, 1, enemy, RB.Formation.LINE, RB.GAP + 4.0)
	w.run(Fixed.TICK_RATE * 2)
	w.issue(Command.hold(w.tick, 0, ids))
	return RB.run(w, 1600, [{"no_ai": true}, {}])


## Side 1 holds its ground in `formation` (a static clump); side 0 attack-moves.
static func _hold_fight(data: GameData, a: Array, b: Array, formation := RB.Formation.CLUMP, ticks := 1600) -> Dictionary:
	var w = RB.World.new(data, 7, 2)
	w.configure_day_night({})
	RB.spawn_army(w, 0, a, RB.Formation.LINE)
	var ids := RB.spawn_army(w, 1, b, formation)
	w.issue(Command.hold(0, 1, ids))
	return RB.run(w, ticks, [{}, {"no_ai": true}])


## `n` of `id` attack an enemy Spitter Mound. Result {killed, lost, ticks}.
static func _vs_tower(data: GameData, id: String, n: int, tower: String) -> Dictionary:
	var w = RB.World.new(data, 7, 2)
	var t = w.spawn_building(tower, 1, Vector2i(Fixed.from_float(20.0), 0))
	var ids: Array[int] = []
	for i in n:
		ids.append(w.spawn_unit(id, 0, Vector2i(0, Fixed.from_float(i * 1.5))).id)
	w.issue(Command.attack(0, 0, ids, t.id))
	for k in 2400:
		w.step()
		if not t.alive:
			break
	var lost := 0
	var hp_lost := 0
	for i in ids:
		var e = w.get_entity(i)
		if e == null:
			lost += 1
		else:
			hp_lost += w.max_hp(e) - e.hp
	return {"killed": not t.alive, "lost": lost, "hp_lost": hp_lost, "ticks": w.tick}


## How many `other` cost the same as `n` of `id`.
static func _count_like(data: GameData, id: String, n: int, other: String) -> int:
	return maxi(1, roundi(float(RB.cost(data, id) * n) / RB.cost(data, other)))
