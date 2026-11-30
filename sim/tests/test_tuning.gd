## Tuning layer (sim/tuning.gd, docs/TUNING.md): multipliers scale a copy of
## the definitions at world creation, never the loaded data; Classic changes
## nothing (same hash as before the layer); tuning is part of the state hash
## and deterministic.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Rules = preload("res://sim/rules.gd")
const Tuning = preload("res://sim/tuning.gd")
const GameData = preload("res://sim/game_data.gd")
const StateHash = preload("res://sim/state_hash.gd")


func _world(data: GameData, block: Dictionary) -> World:
	var w := World.new(data, 3, 2)
	w.set_rules(Rules.from_dict(block))
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	w.spawn_unit("ant_soldier", 0, H.at(4, 4))
	w.spawn_unit("ant_worker", 0, H.at(6, 4))
	w.spawn_resource("food", 500, H.at(-6, 10))
	return w


func test_sanitize_and_resolve() -> void:
	var s := Tuning.sanitize({"unit_hp": 99, "move_speed": 0.0, "bogus": 2, "healing": "x", "income": 1.2345})
	check_eq(s, {"unit_hp": 10.0, "move_speed": 0.1, "income": 1.235}, "clamped, rounded, unknown dropped")
	var v := Tuning.resolve("brutal", {"unit_hp": 2.0})
	check_eq(v["unit_damage"], 1.3, "preset")
	check_eq(v["unit_hp"], 2.0, "override beats preset")
	check_eq(v["gather_rate"], 1.0, "rest 1.0")
	check_eq(Tuning.KEYS.size(), 22, "every multiplier")
	check(Tuning.preset_names().has("epic"), "built-in presets")


func test_classic_keeps_data_and_hash() -> void:
	var data := H.fixture_data()
	var a := World.new(data, 3, 2)
	a.set_rules(Rules.new())
	check(a.data == data, "classic uses the loaded data itself")
	# The rules hash of Classic leaves the tuning fields out (old hashes hold).
	var d := Rules.new().to_dict()
	d.erase("tuning_preset")
	d.erase("tuning")
	var h1 := StateHash.new()
	Rules.new().hash_into(h1)
	var h2 := StateHash.new()
	h2.add_str(JSON.stringify(d, "", true))
	check_eq(h1.value, h2.value, "classic rules hash as before the tuning layer")


func test_preset_scales_a_copy() -> void:
	var data := H.fixture_data()
	var hp: int = data.units["ant_soldier"].hp
	var dmg: int = data.units["ant_soldier"].attack_damage
	var hive_hp: int = data.buildings["ant_hive"].hp
	var w := _world(data, {"tuning_preset": "brutal"})
	check(w.data != data, "tuned copy")
	check_eq(w.data.units["ant_soldier"].hp, Tuning.mul(hp, 800), "unit hp x0.8")
	check_eq(w.data.units["ant_soldier"].attack_damage, Tuning.mul(dmg, 1300), "damage x1.3")
	check_eq(w.data.buildings["ant_hive"].hp, Tuning.mul(hive_hp, 800), "building hp x0.8")
	check_eq(data.units["ant_soldier"].hp, hp, "loaded data untouched")
	check_eq(data.buildings["ant_hive"].hp, hive_hp, "loaded buildings untouched")


func test_speed_time_and_resources() -> void:
	var data := H.fixture_data()
	var w := _world(data, {"tuning": {"move_speed": 2.0, "worker_speed": 1.5, "training_time": 0.5,
		"build_time": 2.0, "resource_amounts": 1.5, "supply_cap": 2.0, "attack_speed": 2.0}})
	var s: GameData.UnitDef = data.units["ant_soldier"]
	check_eq(w.data.units["ant_soldier"].speed, s.speed * 2, "fighter speed")
	check_eq(w.data.units["ant_worker"].speed, Tuning.mul(data.units["ant_worker"].speed, 1500), "worker speed")
	check_eq(w.data.units["ant_soldier"].build_ticks, Tuning.mul(s.build_ticks, 500), "training time")
	check_eq(w.data.buildings["ant_hive"].build_ticks, data.buildings["ant_hive"].build_ticks * 2, "build time")
	check_eq(w.data.units["ant_soldier"].attack_cooldown_ticks, Tuning.div(s.attack_cooldown_ticks, 2000), "attack speed")
	check_eq(w.max_supply, 200, "supply ceiling")
	var node := -1
	for e in w.entities():
		if e.kind == e.Kind.RESOURCE:
			node = e.resource_amount
	check_eq(node, 750, "resource amounts x1.5")


func test_tuning_is_hashed_and_deterministic() -> void:
	var data := H.fixture_data()
	var a := _world(data, {"tuning_preset": "epic"})
	var b := _world(data, {"tuning_preset": "epic"})
	var c := _world(data, {})
	var d := _world(data, {"tuning": {"unit_scale_visual": 1.5}})
	a.run(60)
	b.run(60)
	c.run(60)
	d.run(60)
	check_eq(a.state_hash(), b.state_hash(), "same tuning, same hash")
	check(a.state_hash() != c.state_hash(), "tuning is part of the hash")
	check(d.state_hash() != c.state_hash(), "client-only keys are match settings too")
	check(d.data == data, "client-only keys leave the data alone")
