extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")


func test_loads_fixtures() -> void:
	var data := DataLoader.load_dir(ProjectSettings.globalize_path(H.FIXTURES))
	check(data.is_valid(), "no errors: %s" % [data.errors])
	check_eq(data.units.size(), 5, "units")
	check_eq(data.buildings.size(), 6, "buildings")
	check_eq(data.mutations.size(), 1, "mutations")
	check_eq(data.factions.size(), 1, "factions")
	check(data.skipped.is_empty(), "nothing skipped: %s" % [data.skipped])


func test_normalises_units() -> void:
	var data := H.fixture_data()
	var w = data.units["ant_worker"]
	check_eq(w.hp, 40, "hp")
	check_eq(w.speed, Fixed.speed_per_tick(3.0), "speed per tick")
	check_eq(w.cost, {"food": 50}, "cost ints")
	check_eq(w.gather_amount, 5, "gather amount")
	check_eq(w.gather_ticks, 2 * Fixed.TICK_RATE, "gather seconds -> ticks")
	check_eq(data.units["ant_soldier"].gather_amount, 0, "soldier cannot gather")
	var m = data.mutations["ant_worker_to_soldier"]
	check_eq(m.ticks, 5 * Fixed.TICK_RATE, "mutation seconds -> ticks")
	check_eq(m.cost, {"food": 75, "minerals": 50}, "mutation cost")


func test_display_stats_and_supply_defaults() -> void:
	var data := H.fixture_data()
	var s = data.units["ant_soldier"]
	check_eq(s.name, "ant_soldier", "name falls back to id")
	check_eq(s.armor, 2, "armor")
	check_eq(s.attack_damage, 8, "attack damage")
	check_eq(s.attack_range, Fixed.from_float(0.5), "attack range fixed-point")
	check_eq(s.attack_cooldown_ticks, Fixed.seconds_to_ticks(1.2), "cooldown ticks")
	check_eq(s.supply, 1, "units default to 1 supply")
	check_eq(data.buildings["chitin_forge"].supply, 0, "buildings default to no supply")
	check_eq(data.buildings["ant_hive"].supply, 10, "hive provides supply")


func test_build_fields_and_buildable_list() -> void:
	var data := H.fixture_data()
	var f = data.buildings["ant_feeder"]
	check_eq(f.cost, {"minerals": 120}, "cost")
	check_eq(f.build_ticks, 30 * Fixed.TICK_RATE, "build seconds -> ticks")
	check_eq(f.income, {"food": 30}, "income")
	check_eq(f.requires, ["ant_hive"] as Array[String], "requires")
	var ids: Array[String] = []
	for b in data.buildable_by("ant_worker"):
		ids.append(b.id)
	check_eq(ids, ["ant_feeder", "ant_fungus_garden", "ant_hive", "chitin_forge", "ant_evolution_tower"] as Array[String],
		"base ants: no species-only tunnel")
	var yellow: Array[String] = []
	for b in data.buildable_by("ant_worker", "yellow_ants"):
		yellow.append(b.id)
	check(yellow.has("ant_tunnel_mouth"), "yellow ants can dig tunnels: %s" % [yellow])
	check(data.units["ant_flyer"].air, "movement air")
	check_eq(data.units["ant_flyer"].flight_height, 3000, "flight height fixed-point")
	check(data.units["ant_spitter"].can_target_air(), "anti-air from attack.targets")
	check(not data.units["ant_soldier"].can_target_air(), "melee is ground only")
	check(data.buildable_by("ant_soldier").is_empty(), "soldiers cannot build")


func test_faction_start() -> void:
	var data := H.fixture_data()
	var f = data.factions["ants"]
	check_eq(f.worker, "ant_worker", "worker")
	check_eq(f.start_resources, {"food": 200, "minerals": 100}, "start resources")
	check_eq(f.start_buildings, ["ant_hive"] as Array[String], "start buildings")
	check_eq(f.start_units, [{"id": "ant_worker", "count": 4}] as Array[Dictionary], "start units")


func test_dropoff_comes_from_tag() -> void:
	var data := H.fixture_data()
	check(data.buildings["ant_hive"].is_dropoff(), "hive tagged dropoff")
	check(not data.buildings["chitin_forge"].is_dropoff(), "forge is not a dropoff")


func test_find_mutation() -> void:
	var data := H.fixture_data()
	check(data.find_mutation("ant_worker", "chitin_forge") != null, "worker in forge")
	check(data.find_mutation("ant_worker", "ant_hive") == null, "worker in hive")
	check(data.find_mutation("ant_soldier", "chitin_forge") == null, "soldier in forge")


func test_reports_invalid_data() -> void:
	var data := DataLoader.load_dir(ProjectSettings.globalize_path(H.INVALID_FIXTURES))
	check(not data.is_valid(), "invalid data flagged")
	var all := "\n".join(data.errors)
	for needle: String in ["invalid id 'Bad Id'", "'hp' is required", "'speed' must be",
			"unknown from_unit 'ghost'", "unknown building 'nowhere'", "broken_json.json"]:
		check(all.contains(needle), "error mentions %s; got:\n%s" % [needle, all])


func test_missing_dir_is_an_error() -> void:
	var data := DataLoader.load_dir("/nonexistent/bug-wars-data")
	check(not data.is_valid(), "missing dir flagged")


func test_species_remove_lists_hide_content() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "shipped data loads: %s" % [data.errors])
	var red: Array[String] = []
	for b in data.buildable_by("ant_worker", "red_ants"):
		red.append(b.id)
	check(red.has("red_ember_nest") and not red.has("ant_venom_nest"),
		"red ants swap the Venom Nest for the Ember Nest: %s" % [red])
	check(not data.available_to_species("mut_ant_worker_to_spitter", "red_ants"), "red ants lose the spitter mutation")
	check(data.available_to_species("mut_ant_worker_to_spitter", ""), "base ants keep it")
	check(not data.available_to_species("mut_yellow_worker_to_runner", "red_ants"), "yellow-only mutation hidden from red")


func test_legacy_attack_defaults() -> void:
	var data := H.fixture_data()
	var soldier = data.units["ant_soldier"]
	check(not soldier.is_ranged(), "range 0.5 without kind: melee")
	check_eq(soldier.damage_type, "bite", "melee default damage type")
	check_eq(soldier.armor_type, "medium", "unit default armor type")
	check_eq(soldier.attack_windup_ticks, 0, "no windup by default")
	var spitter = data.units["ant_spitter"]
	check(spitter.is_ranged(), "range 4.5 without kind: ranged")
	check_eq(spitter.damage_type, "pierce", "ranged default damage type")
	check_eq(spitter.projectile_speed, Fixed.speed_per_tick(DataLoader.DEFAULT_PROJECTILE_SPEED), "default projectile speed")
	check(spitter.projectile_homing, "homing by default")
	check(spitter.can_target_air() and spitter.can_target_ground(), "legacy targets list still read")
	check_eq(data.buildings["ant_hive"].armor_type, "structure", "building default armor type")
	check_eq(data.damage_percent("acid", "structure"), 100, "no table: 100%")


func test_shipped_attack_fields() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "shipped data loads: %s" % [data.errors])
	var spitter = data.units["ant_spitter"]
	check(spitter.is_ranged(), "spitter is ranged")
	check_eq(spitter.damage_type, "acid", "acid spit")
	check(not spitter.projectile_homing, "lobbed: ballistic")
	check_eq(spitter.attack_windup_ticks, Fixed.seconds_to_ticks(0.4), "windup seconds -> ticks")
	check_eq(spitter.projectile_speed, Fixed.speed_per_tick(9.0), "projectile speed per tick")
	check_eq(spitter.splash_radius, Fixed.from_float(0.6), "splash fixed-point")
	check(spitter.can_target_air() and spitter.can_target_ground(), "anti-air via can_target_air")
	check(not data.units["ant_soldier"].can_target_air(), "soldier ground only")
	check_eq(data.units["spider_trapdoor"].bonus_vs, {"ranged": 125}, "bonus_vs percent")
	check_eq(data.units["ant_rhino_beetle"].armor_type, "armored", "armor type")
	check_eq(data.damage_percent("acid", "structure"), 150, "table: acid good vs buildings")
	check_eq(data.damage_percent("pierce", "armored"), 60, "table: pierce weak vs armored")
	# Every melee/ranged tag in data agrees with the attack kind.
	for u in data.units.values():
		if u.has_tag("ranged"):
			check(u.is_ranged(), "%s tagged ranged" % u.id)
		if u.has_tag("melee"):
			check(not u.is_ranged(), "%s tagged melee" % u.id)


func test_player_text_is_loaded() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	# Compare with the file, not a copy of the wording: game text is rewritten often.
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		DataLoader.default_data_dir().path_join("units/ants/ant_worker.json")))
	check(not data.units["ant_worker"].description.is_empty()
		and data.units["ant_worker"].description == str(raw["description"]), "unit description")
	check(not data.units["ant_soldier"].tooltip.is_empty(), "unit tooltip")
	check(not data.buildings["ant_hive"].description.is_empty() and not data.buildings["ant_hive"].tooltip.is_empty(), "building text")
	check(not data.abilities["queen_royal_jelly"].tooltip.is_empty(), "ability tooltip")
	check(not data.units["hero_queen_ant"].description.is_empty(), "hero text reaches its unit side")
