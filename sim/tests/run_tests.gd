## Headless sim tests:
##   godot --headless --path client -s res://sim/tests/run_tests.gd
## Exits 0 when every test passes, 1 otherwise (for CI).
extends SceneTree

const TestRunner = preload("test_runner.gd")
const SUITES := [
	preload("test_fixed.gd"),
	preload("test_data_loader.gd"),
	preload("test_world.gd"),
	preload("test_mutation.gd"),
	preload("test_evolution.gd"),
	preload("test_fusion.gd"),
	preload("test_element_balance.gd"),
	preload("test_determinism.gd"),
	preload("test_build.gd"),
	preload("test_order_queue.gd"),
	preload("test_rally.gd"),
	preload("test_air_tunnels.gd"),
	preload("test_air_layer.gd"),
	preload("test_bees.gd"),
	preload("test_combat.gd"),
	preload("test_ranged_melee.gd"),
	preload("test_balance.gd"),
	preload("test_coop_build.gd"),
	preload("test_building_crews.gd"),
	preload("test_coop_build_hash.gd"),
	preload("test_defenses.gd"),
	preload("test_day_night.gd"),
	preload("test_map.gd"),
	preload("test_teams.gd"),
	preload("test_terrain.gd"),
	preload("test_movement.gd"),
	preload("test_game_speed.gd"),
	preload("test_separation.gd"),
	preload("test_heroes.gd"),
	preload("test_hero_forms.gd"),
	preload("test_hero_roster.gd"),
	preload("test_abilities.gd"),
	preload("test_micro.gd"),
	preload("test_loot.gd"),
	preload("test_healing.gd"),
	preload("test_healing_data.gd"),
	preload("test_match_rules.gd"),
	preload("test_roster.gd"),
	preload("test_ballistic.gd"),
	preload("test_fog.gd"),
	preload("test_bot_micro.gd"),
	preload("test_bot_match.gd"),
	preload("test_command_fuzz.gd"),
	preload("test_defender.gd"),
	preload("test_nav_open.gd"),
	preload("test_sandbox.gd"),
	preload("test_demo_tour.gd"),
	preload("test_neutral.gd"),
	preload("test_neutral_structures.gd"),
	preload("test_neutral_plants.gd"),
	preload("test_raids.gd"),
	preload("test_research.gd"),
]


func _init() -> void:
	quit(0 if TestRunner.run(SUITES) == 0 else 1)
