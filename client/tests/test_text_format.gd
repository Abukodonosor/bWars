## Placeholder formatter (scripts/ui/text_format.gd). The same cases as
## tools/tests/test_text_format.py, so the UI and the validator agree.
extends "res://sim/tests/test_case.gd"

const TF = preload("res://scripts/ui/text_format.gd")

const UNIT := {"id": "ant_spitter", "hp": 120.0, "armor": 0.0, "speed": 3.0,
	"attack": {"kind": "ranged", "dmg": 15.0, "range": 4.5, "cooldown": 1.3, "splash_radius": 0.6,
		"damage_type": "acid"},
	"cost": {"food": 0.0, "minerals": 0.0}}
const ABILITY := {"id": "formic_spray", "max_level": 3.0, "range": 5.0, "radius": 2.0, "cooldown": 10.0,
	"mana": 90.0, "cooldown_per_level": -2.0,
	"effects": [
		{"type": "damage", "amount": 90.0, "amount_per_level": 55.0},
		{"type": "stat_mod", "stat": "armor", "add": -2.0, "add_per_level": -1.0, "duration": 8.0},
		{"type": "stat_mod", "stat": "speed", "mul": 0.7, "duration": 3.0},
	]}
const HERO := {"id": "queen", "max_level": 10.0, "base_stats": {"hp": 100.0, "attack": {"dmg": 2.0, "range": 1.0}},
	"forms": [{"level": 5.0, "id": "winged", "attack": {"range": 5.0}}]}
const BUILDING := {"id": "forge", "cost": {"food": 50.0, "minerals": 140.0},
	"build": {"workers_required": 2.0, "workers_max": 4.0, "time": 40.0},
	"tunnel": {"travel_time": 4.0, "capacity": 3.0}, "income": {"food": 30.0}}


func test_aliases_on_a_unit() -> void:
	check_eq(TF.render("{damage} {damage_type} dmg, range {range}, every {cooldown}s", UNIT),
		"15 acid dmg, range 4.5, every 1.3s", "attack aliases")
	check_eq(TF.render("splash {splash}, {hp} HP", UNIT), "splash 0.6, 120 HP", "splash and hp")


func test_dotted_paths() -> void:
	check_eq(TF.render("{attack.range} / {cost.minerals}", UNIT), "4.5 / 0", "nested keys")
	check_eq(TF.render("{effects.1.duration}s", ABILITY), "8s", "list index")


func test_per_level_and_rank() -> void:
	check_eq(TF.render("{damage} damage", ABILITY), "90/145/200 damage", "every rank")
	check_eq(TF.render("{cooldown}s", ABILITY), "10/8/6s", "top-level per-level field")
	check_eq(TF.render("{damage}", ABILITY, 2), "145", "rank 2 only")
	check_eq(TF.render("{damage}", ABILITY, 9), "200", "rank clamped")


func test_selectors_and_modifiers() -> void:
	check_eq(TF.render("{effects[stat_mod:armor].add|abs}", ABILITY), "2/3/4", "selector + abs")
	check_eq(TF.render("{slow}", ABILITY), "30%", "slow alias")
	check_eq(TF.render("{duration}", ABILITY), "8", "first effect duration")
	var aura := {"max_level": 3.0, "effects": [{"type": "stat_mod", "stat": "damage", "mul": 1.1, "mul_per_level": 0.05}]}
	check_eq(TF.render("+{effects[stat_mod:damage].mul|pct}", aura), "+10%/15%/20%", "pct per rank")


func test_parent_fallback() -> void:
	check_eq(TF.render("range {range}, {damage} dmg, level {level}", HERO["forms"][0], 0, HERO),
		"range 5, 2 dmg, level 5", "form falls back to its hero")
	check_eq(TF.render("{add|abs} armor for {duration}s, {radius} wide", ABILITY["effects"][1], 0, ABILITY),
		"2/3/4 armor for 8s, 2 wide", "effect falls back to its ability")


func test_buildings_and_cost() -> void:
	check_eq(TF.render("{workers}-{workers_max} workers, {time}s, {cost}", BUILDING),
		"2-4 workers, 40s, 50 food, 140 minerals", "building aliases")
	check_eq(TF.render("{travel_time}s, {capacity} at once, +{income} food", BUILDING),
		"4s, 3 at once, +30 food", "tunnel and income")
	check_eq(TF.render("{cost}", UNIT), "free", "zero cost")


func test_heal_aliases() -> void:
	var heal := {"max_level": 1.0, "autocast_threshold": 60.0,
		"effects": [{"type": "heal", "amount": 20.0}, {"type": "hot", "hps": 5.0, "duration": 8.0}]}
	check_eq(TF.render("{heal} now, {hps}/s for {duration}s, below {threshold}%", heal),
		"20 now, 5/s for 8s, below 60%", "heal, hot and threshold")


func test_unknown_stays_visible() -> void:
	check_eq(TF.render("{heal} and {damage|double}", UNIT), "{heal} and {damage|double}", "unresolved kept")
	check_eq(TF.render("Plain words.", UNIT), "Plain words.", "no placeholders")


func test_real_data_resolves() -> void:
	# The shipped data: every tooltip renders without a raw placeholder left.
	var t := TF.text("unit", "ant_spitter", "tooltip")
	check(not t.is_empty() and t.find("{") < 0, "spitter tooltip filled: %s" % t)
	var form := TF.form_text("hero_queen_ant", "hero_queen_ant_hybrid", "description")
	check(not form.is_empty() and form.find("{") < 0, "form text filled: %s" % form)
	var buff := TF.effect_text("queen_formic_spray", 1, "description", 2)
	check(not buff.is_empty() and buff.find("{") < 0, "status text filled: %s" % buff)
	check_eq(str(TF.glossary("supply").get("term", "")), "Supply", "glossary entry")
	check_eq(TF.text("ability", "queen_formic_spray", "tooltip", 2).find("160 damage") >= 0, true, "rank 2 value (99 + 61 after the damage pass)")


func test_every_data_text_fills() -> void:
	# tools/validate.py proves this in Python; this proves the GDScript twin agrees.
	var n := 0
	for kind: String in ["unit", "building", "mutation", "hero", "ability"]:
		for id: String in TF._index.get(kind, {}):
			var d: Dictionary = TF.entry(kind, id)
			for field in ["description", "tooltip"]:
				var t := TF.text(kind, id, field)
				check(not t.is_empty() and t.find("{") < 0, "%s %s %s: %s" % [kind, id, field, t])
				n += 1
			for f: Dictionary in d.get("forms", []):
				var ft := TF.form_text(id, str(f["id"]), "tooltip")
				check(not ft.is_empty() and ft.find("{") < 0, "form %s: %s" % [f["id"], ft])
			var effects: Array = d.get("effects", [])
			for i in effects.size():
				if (effects[i] as Dictionary).has("description"):
					var et := TF.effect_text(id, i, "description")
					check(et.find("{") < 0, "effect %s#%d: %s" % [id, i, et])
	check(n > 100, "rendered %d texts" % n)
