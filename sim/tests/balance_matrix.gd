## Balance matrix for the unit roster (docs/UNIT_ROSTER.md, Agent Q).
##   godot --headless --path client -s res://sim/tests/balance_matrix.gd [-- quick]
## Runs deterministic equal-cost battles and exits 1 when balance breaks:
## 1. Every roster unit, fielded as half of an army next to its faction's T1
##    escort, against every other unit fielded the same way (three budgets).
##    Its win rate against that average must stay within 30-70%.
## 2. Counter relationships from the roster doc hold (no inverted counter).
## 3. Colony vs Silk Court, and the Hive (bees) vs each, mixed armies by tier,
##    by day, by night and with the clock off: roughly even (35-65%).
## 4. Red vs Yellow Ants (species overrides applied), by day and by night.
## "quick" runs one budget instead of two; "only=<part>" runs one part.
extends SceneTree

const RB = preload("res://sim/tests/roster_battle.gd")
const GameData = preload("res://sim/game_data.gd")
const Balance = preload("res://sim/balance.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")

const BUDGETS := [800, 1200, 1600]
const RATE_MIN := 0.30
const RATE_MAX := 0.70
const FACTION_MIN := 0.35
const FACTION_MAX := 0.65
## Each faction's T1 escort; the unit under test fills the other half.
const ESCORT := {
	"ants": [["ant_soldier", 0.25], ["ant_spitter", 0.25]],
	"spiders": [["spider_trapdoor", 0.25], ["spider_weaver", 0.25]],
	"bees": [["bee_guard", 0.25], ["bee_stinger_archer", 0.25]],
}
## Mixed armies by tier for the faction and species checks (budget shares).
const COMPS := {
	"ants": [
		[["ant_soldier", 0.5], ["ant_spitter", 0.3], ["ant_nurse", 0.2]],
		[["ant_soldier", 0.3], ["ant_spitter", 0.2], ["ant_major", 0.2], ["ant_burster", 0.1], ["ant_resin_layer", 0.1], ["ant_jelly_carrier", 0.1]],
		[["ant_soldier", 0.2], ["ant_spitter", 0.15], ["ant_major", 0.15], ["ant_bullet_ant", 0.15], ["ant_bombardier_beetle", 0.15], ["ant_herald", 0.1], ["ant_alate", 0.1]],
	],
	"spiders": [
		[["spider_trapdoor", 0.45], ["spider_weaver", 0.35], ["spider_silk_healer", 0.2]],
		[["spider_trapdoor", 0.25], ["spider_weaver", 0.2], ["spider_widow", 0.2], ["spider_wolf", 0.15], ["spider_snare_weaver", 0.1], ["spider_cocoon_tender", 0.1]],
		[["spider_trapdoor", 0.2], ["spider_weaver", 0.15], ["spider_widow", 0.1], ["spider_wolf", 0.1], ["spider_spitting_sniper", 0.15], ["spider_silk_slinger", 0.15], ["spider_orb_weaver", 0.15]],
	],
	"bees": [
		[["bee_guard", 0.45], ["bee_stinger_archer", 0.35], ["bee_royal_nurse", 0.2]],
		[["bee_guard", 0.25], ["bee_stinger_archer", 0.2], ["bee_wasp_raider", 0.2], ["bee_sting_bomber", 0.1], ["bee_honey_dripper", 0.15], ["bee_pollen_drifter", 0.1]],
		[["bee_guard", 0.2], ["bee_stinger_archer", 0.15], ["bee_hornet", 0.2], ["bee_honey_bomber", 0.15], ["bee_banner_drone", 0.1], ["bee_wasp_raider", 0.1], ["bee_royal_nurse", 0.1]],
	],
	"red_ants": [
		[["ant_soldier", 0.5], ["red_fire_spitter", 0.3], ["ant_nurse", 0.2]],
		[["ant_soldier", 0.3], ["red_fire_spitter", 0.2], ["ant_major", 0.2], ["ant_burster", 0.15], ["ant_resin_layer", 0.15]],
		[["ant_soldier", 0.25], ["red_fire_spitter", 0.15], ["ant_major", 0.15], ["ant_bullet_ant", 0.2], ["ant_bombardier_beetle", 0.15], ["ant_herald", 0.1]],
	],
	"yellow_ants": [
		[["ant_soldier", 0.5], ["ant_spitter", 0.3], ["ant_nurse", 0.2]],
		[["ant_soldier", 0.3], ["ant_spitter", 0.2], ["yellow_runner", 0.2], ["ant_alate", 0.15], ["ant_resin_layer", 0.15]],
		[["ant_soldier", 0.25], ["ant_spitter", 0.15], ["yellow_runner", 0.15], ["ant_bullet_ant", 0.2], ["ant_bombardier_beetle", 0.15], ["ant_herald", 0.1]],
	],
}
## Two budgets so one battle cannot swing the faction and species checks.
const FACTION_BUDGETS := [1400, 2000]

var failures: Array[String] = []
var quick := false


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	quick = args.has("quick")
	# only=matrix|counters|factions|species runs one part (while tuning).
	var only := ""
	for a in args:
		if a.begins_with("only="):
			only = a.substr(5)
	var t0 := Time.get_ticks_msec()
	var data := RB.data_for()
	if only in ["", "matrix"]:
		unit_matrix(data)
	if only in ["", "counters"]:
		counters(data)
	if only in ["", "factions"]:
		factions(data)
	if only in ["", "species"]:
		species()
	print("\nbalance matrix: %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	if failures.is_empty():
		print("balance matrix: ok")
		quit(0)
	else:
		print("balance matrix: %d failure(s)" % failures.size())
		for f in failures:
			print("  - " + f)
		quit(1)


func expect(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


## Fighting roster units of both factions (no workers, summons, ground
## effects or heroes), by faction, tier, then id.
static func roster(data: GameData) -> Array[String]:
	var out: Array[String] = []
	for id: String in data.units:
		var u: GameData.UnitDef = data.units[id]
		if not ["ants", "spiders", "bees"].has(u.faction) or u.has_tag("worker") or u.has_tag("summoned") \
				or u.has_tag("hero") or u.has_tag("ground_effect") or RB.cost(data, id) <= 1:
			continue
		out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		var ua: GameData.UnitDef = data.units[a]
		var ub: GameData.UnitDef = data.units[b]
		if ua.faction != ub.faction:
			return ua.faction < ub.faction
		if ua.tier != ub.tier:
			return ua.tier < ub.tier
		return a < b)
	return out


## Share of the army the unit under test takes: supports, healers and
## kamikazes work through the army around them (nobody fields half an army
## of them), so they are a quarter of it.
static func share_for(data: GameData, id: String) -> float:
	var u: GameData.UnitDef = data.units[id]
	return 0.25 if u.has_tag("support") or u.has_tag("healer") or u.has_tag("kamikaze") else 0.5


## The unit's share (rounded to whole units), with the escort buying the rest,
## so both armies cost the same within one escort unit.
static func army_for(data: GameData, id: String, budget: int) -> Array:
	var n := RB.count_for(data, id, int(budget * share_for(data, id)))
	var rest := budget - n * RB.cost(data, id)
	var out := [[id, n]]
	if rest > 0:
		for m in ESCORT[data.units[id].faction]:
			var k := roundi(rest * 2.0 * float(m[1]) / RB.cost(data, m[0]))
			if k > 0:
				out.append([m[0], k])
	return out


static func score(r: Dictionary) -> float:
	return 1.0 if r.winner == 0 else (0.0 if r.winner == 1 else 0.5)


func unit_matrix(data: GameData) -> void:
	print("== unit matrix (row's army vs column's army, win %, each army = unit 50% (supports, healers, kamikazes 25%) + its faction's T1 escort)")
	var ids := roster(data)
	var n := ids.size()
	var wins := []
	for i in n:
		var row := []
		row.resize(n)
		row.fill(0.0)
		wins.append(row)
	var budgets: Array = [BUDGETS[1]] if quick else BUDGETS
	for i in n:
		for j in range(i + 1, n):
			for budget: int in budgets:
				var r := RB.fight(data, army_for(data, ids[i], budget), army_for(data, ids[j], budget))
				var s := score(r)
				wins[i][j] += s / budgets.size()
				wins[j][i] += (1.0 - s) / budgets.size()
	var header := "%-24s" % ""
	for j in n:
		header += " %3s" % _short(ids[j])
	print(header + "   rate")
	for i in n:
		var line := "%-24s" % ids[i]
		var total := 0.0
		for j in n:
			line += "   -" if i == j else " %3d" % roundi(wins[i][j] * 100.0)
			total += 0.0 if i == j else wins[i][j]
		var rate := total / (n - 1)
		print(line + "   %3d%%" % roundi(rate * 100.0))
		expect(rate >= RATE_MIN and rate <= RATE_MAX, "%s win rate %d%% within %d-%d%%" % [ids[i],
			roundi(rate * 100.0), roundi(RATE_MIN * 100), roundi(RATE_MAX * 100)])


static func _short(id: String) -> String:
	var parts := id.split("_")
	return (parts[0][0] + parts[parts.size() - 1].substr(0, 2)).to_upper()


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


## Faction pairs for the mixed-army check (first name = side 0).
const FACTION_PAIRS := [["ants", "spiders"], ["bees", "ants"], ["bees", "spiders"]]


func factions(data: GameData) -> void:
	for pair in FACTION_PAIRS:
		print("== %s vs %s (mixed armies at %s, by tier and time of day)" % [pair[0], pair[1], FACTION_BUDGETS])
		var total := 0.0
		var games := 0
		for tier in 3:
			var line := "  T%d:" % (tier + 1)
			for tod in ["", "day", "night"]:
				line += "  %s %s" % [tod if tod != "" else "clock off", pair[0]]
				for budget: int in FACTION_BUDGETS:
					var r := RB.fight(data, RB.army(data, COMPS[pair[0]][tier], budget),
						RB.army(data, COMPS[pair[1]][tier], budget), RB.Formation.LINE, RB.Formation.LINE, tod, 2400)
					line += " %s(%.2f/%.2f)" % [_wl(r), r.value[0], r.value[1]]
					total += score(r)
					games += 1
			print(line)
		var rate := total / games
		expect(rate >= FACTION_MIN and rate <= FACTION_MAX, "%s win %d%% of mixed-army games vs %s (%d-%d%%)" % [
			pair[0], roundi(rate * 100.0), pair[1], roundi(FACTION_MIN * 100), roundi(FACTION_MAX * 100)])


func species() -> void:
	print("== Red vs Yellow Ants (species overrides applied), and each vs Silk Court")
	var data := RB.species_matchup_data(["red_ants", "yellow_ants"])
	var pairs := [["red_ants", "yellow_ants"], ["red_ants", "spiders"], ["yellow_ants", "spiders"]]
	for p in pairs:
		var total := 0.0
		var games := 0
		var line := "  %s vs %s:" % p
		for tier in 3:
			for tod in ["day", "night"]:
				line += " T%d %s " % [tier + 1, tod]
				for budget: int in FACTION_BUDGETS:
					var a := RB.army(data, RB.species_mix(data, p[0], COMPS[p[0]][tier]), budget)
					var b := RB.army(data, RB.species_mix(data, p[1], COMPS[p[1]][tier]), budget)
					var r := RB.fight(data, a, b, RB.Formation.LINE, RB.Formation.LINE, tod, 2400)
					line += _wl(r)
					total += score(r)
					games += 1
		print(line)
		var rate := total / games
		expect(rate >= FACTION_MIN - 0.05 and rate <= FACTION_MAX + 0.05, "%s win %d%% vs %s (%d-%d%%)" % [p[0],
			roundi(rate * 100.0), p[1], roundi((FACTION_MIN - 0.05) * 100), roundi((FACTION_MAX + 0.05) * 100)])


static func _wl(r: Dictionary) -> String:
	return "W" if r.winner == 0 else ("L" if r.winner == 1 else "D")
