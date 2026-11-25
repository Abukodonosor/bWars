## Stat provider for the centre panel (stat_lines.gd) on the real data:
## values per unit type, damage/armor types, DPS, the damage-table tooltips
## and armor formula, modified values, and a colour for every type in data.
extends "res://sim/tests/test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const StatLines = preload("res://scripts/ui/stat_lines.gd")
const Fixed = preload("res://sim/fixed.gd")


func _world() -> World:
	return World.new(DataLoader.load_dir(DataLoader.default_data_dir()), 1, 2)


func test_melee_unit_from_data() -> void:
	var w := _world()
	var d: GameData.UnitDef = w.data.units["ant_soldier"]
	var s := StatLines.unit_stats(w, null, "ant_soldier")
	check_eq(s["damage"], d.attack_damage, "damage from data")
	check_eq(s["damage_type"], d.damage_type, "damage type from data")
	check_eq(s["attack_kind"], "melee", "attack kind")
	check_eq(s["range_text"], "Melee", "melee range reads 'Melee'")
	check_eq(s["armor_type"], d.armor_type, "armor type from data")
	check_eq(s["armor"], d.armor, "armor value")
	check(is_equal_approx(s["dps"], d.attack_damage / (d.attack_cooldown_ticks / float(World.TICK_RATE))), "DPS = damage / cooldown")
	var lines := StatLines.lines(s)
	check(lines[0].contains("Damage %d %s (melee)" % [d.attack_damage, d.damage_type]) and lines[0].contains("Range Melee"),
		"line: %s" % lines[0])
	check(lines[1].begins_with("Armor %d %s" % [d.armor, d.armor_type]), "line: %s" % lines[1])


func test_ranged_unit_shows_a_number() -> void:
	var w := _world()
	var s := StatLines.unit_stats(w, null, "spider_weaver")
	check_eq(s["attack_kind"], "ranged", "weaver is ranged")
	check_eq(s["range_text"], "%.1f" % Fixed.to_float(w.data.units["spider_weaver"].attack_range), "range as a number")


func test_damage_and_armor_tooltips_follow_the_table() -> void:
	var w := _world()
	var dt := StatLines.damage_tooltip(w.data, "pierce")
	for a: String in GameData.ARMOR_TYPES:
		check(dt.contains("%d%% vs %s" % [w.data.damage_percent("pierce", a), a.capitalize()]), "pierce vs %s in: %s" % [a, dt])
	var at := StatLines.armor_tooltip(w.data, "armored", 2)
	for t: String in GameData.DAMAGE_TYPES:
		check(at.contains("%s %d%%" % [t, w.data.damage_percent(t, "armored")]), "armored takes %s in: %s" % [t, at])
	check(at.contains("100 / (100 + %d × armor)" % StatLines.armor_step()) and StatLines.armor_step() > 0, "formula line")
	check(at.contains("keeps %.0f%%" % (World.damage_against(100000, 2) / 1000.0)), "armor 2 keeps what the sim keeps")
	var weaver_bonus: Dictionary = w.data.units["spider_trapdoor"].bonus_vs
	if not weaver_bonus.is_empty():
		check(StatLines.damage_tooltip(w.data, "bite", weaver_bonus).contains("Bonus:"), "bonus damage vs tags listed")


func test_modified_values_are_coloured() -> void:
	check_eq(StatLines.modified(13, 13), "13", "unchanged: plain")
	check(StatLines.modified(13, 17).contains("(+4)") and StatLines.modified(13, 17).contains(StatLines.UP.to_html(false)), "bonus in green")
	check(StatLines.modified(13, 10).contains("(-3)") and StatLines.modified(13, 10).contains(StatLines.DOWN.to_html(false)), "penalty in red")


func test_live_hero_stats() -> void:
	var w := _world()
	var hero := w.spawn_unit("hero_queen_ant", 0, Vector2i(10000, 10000))
	var s := StatLines.unit_stats(w, hero)
	check(s["damage"] >= s["damage_base"], "hero damage includes level bonuses (%d >= %d)" % [s["damage"], s["damage_base"]])
	check(s["attrs"].size() == 3 and s["attrs"][0][0] == "STR", "hero attributes")


func test_every_type_in_data_has_a_colour() -> void:
	var w := _world()
	var damage_types := {}
	var armor_types := {}
	for u: GameData.UnitDef in w.data.units.values():
		damage_types[u.damage_type] = true
		armor_types[u.armor_type] = true
	for b: GameData.BuildingDef in w.data.buildings.values():
		if "armor_type" in b:
			armor_types[b.armor_type] = true
	for t: String in w.data.damage_table:
		damage_types[t] = true
		for a: String in w.data.damage_table[t]:
			armor_types[a] = true
	for t: String in GameData.DAMAGE_TYPES:
		damage_types[t] = true
	for a: String in GameData.ARMOR_TYPES:
		armor_types[a] = true
	for t: String in damage_types:
		check(StatLines.DAMAGE_COLORS.has(t), "damage type '%s' has a colour" % t)
	for a: String in armor_types:
		check(StatLines.ARMOR_COLORS.has(a), "armor type '%s' has a colour" % a)
