## Budgets, thresholds, army compositions and shared helpers of the balance
## matrix (balance_matrix.gd, through balance_matrix_counters.gd). Split from
## balance_matrix.gd to keep each file under the line limit.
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
