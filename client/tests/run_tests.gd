## Headless client logic tests (selection, orders):
##   godot --headless --path client -s res://tests/run_tests.gd
## Exits 0 when every test passes, 1 otherwise.
extends SceneTree

const TestRunner = preload("res://sim/tests/test_runner.gd")
const SUITES := [
	preload("test_selection.gd"),
	preload("test_orders.gd"),
	preload("test_evolution_logic.gd"),
	preload("test_paths_placement.gd"),
	preload("test_graphics.gd"),
	preload("test_collision_overlay.gd"),
	preload("test_settings.gd"),
	preload("test_camera_settings.gd"),
	preload("test_resource_info.gd"),
	preload("test_text_format.gd"),
	preload("test_icons.gd"),
	preload("test_hover_info.gd"),
	preload("test_stat_lines.gd"),
	preload("test_input_mode.gd"),
	preload("test_idle_workers.gd"),
	preload("test_match_options.gd"),
	preload("test_menu_layout.gd"),
	preload("test_fog_client.gd"),
	preload("test_models_cover_data.gd"),
	preload("test_match_end.gd"),
	preload("test_tuning_ui.gd"),
	preload("test_order_actions.gd"),
	preload("test_dashboard.gd"),
	preload("test_beginner.gd"),
	preload("test_building_purpose.gd"),
	preload("test_card_tags.gd"),
	preload("test_build_slots.gd"),
]


## _initialize, not _init: the menu layout tests add Controls to the root,
## which only exists once this SceneTree is the main loop.
func _initialize() -> void:
	quit(0 if TestRunner.run(SUITES) == 0 else 1)
