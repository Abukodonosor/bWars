## Screenshot runner: opens the editor, drives it through a scripted tour and
## saves PNGs, so layout changes can be reviewed without clicking around.
##   godot --path client --rendering-driver opengl3 res://editor/tools/screenshots.tscn -- --out=/tmp/bugwars [--only=name]
## Needs a display (not --headless): the PNGs come from the real viewport.
extends Node

const EditorMain = preload("res://editor/editor_main.gd")

var out_dir := "/tmp/bugwars"
var only := ""
var editor: EditorMain


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1600, 900)
	editor = preload("res://editor/editor_main.tscn").instantiate()
	add_child(editor)
	_tour.call_deferred()
	# Never hang a CI box or a terminal if the tour breaks.
	get_tree().create_timer(120.0).timeout.connect(func() -> void: get_tree().quit(1))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if not only.is_empty() and not shot_name.contains(only):
		return
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join("editor_" + shot_name + ".png")
	img.save_png(path)
	print("saved ", path)


func _tour() -> void:
	await _frames(20)
	var me = editor.map_editor
	# 1. Map overview with the Twin Hollows map.
	await _shot("01_map_overview")
	# 2. Terrain sculpting close-up with brush ring and grid.
	me.view.rig.focus(Vector3(64, 0, 64))
	me.view.rig.set_distance(45)
	me.toggle_grid()
	me._select_brush(me.MapDocument.Brush.RAISE)
	await _frames(4)
	Input.warp_mouse(Vector2(800, 430))
	# A few real edits so the history panel shows steps (never saved).
	var doc = me.doc
	doc.begin_edit("Raise terrain")
	for i in 12:
		doc.apply_brush(doc.Brush.RAISE, Vector2(70 + i * 0.8, 52), 5.0, 0.6)
	doc.commit_edit()
	doc.edit("Paint terrain", func() -> void: doc.apply_brush(doc.Brush.PAINT, Vector2(58, 72), 3.0, 1.0, 3))
	doc.edit("Place Minerals (small)", func() -> void: doc.add_object("resources", {"resource": "minerals", "amount": 1500, "x": 60.0, "y": 60.0}))
	await _shot("02_map_terrain_brush")
	me.toggle_grid()
	# 3. Objects palette + a selected creep camp in the inspector.
	me.set_category("camps")
	var camp_id: int = me.doc.map.creep_camps[2]["id"]
	me.doc.set_selection([camp_id])
	me.frame_selection()
	await _shot("03_map_objects_inspector")
	# 4. A selected tunnel entrance.
	me.set_category("tunnels")
	me.doc.set_selection([int(me.doc.map.buildings[0]["id"])])
	me.view.rig.focus(Vector3(74, 0, 80))
	me.view.rig.set_distance(80)
	await _shot("04_map_tunnel")
	# 5. Map tab with validation.
	me.doc.set_selection([])
	me._tabs.current_tab = 2
	await _shot("05_map_properties")
	me._tabs.current_tab = 0
	# 6. Data editor.
	editor.set_module(editor.Module.DATA)
	await _shot("06_data_units")
	if editor.data_editor.has_method("select_record"):
		editor.data_editor.select_record("unit", "ant_soldier")
		await _shot("07_data_unit_form")
		editor.data_editor.select_record("mutation", "mut_ant_worker_to_soldier")
		await _shot("08_data_mutation")
	# 9. Tech tree.
	editor.set_module(editor.Module.GRAPH)
	await _frames(10)
	await _shot("09_tech_graph")
	# Dialogs.
	editor.set_module(editor.Module.MAP)
	editor._show_new_map()
	await _shot("11_dialog_new_map")
	for c in editor.get_children():
		if c is ConfirmationDialog and c.title == "New Map":
			c.hide()
	editor._on_help_menu(0)
	await _shot("12_dialog_shortcuts")
	for c in editor.get_children():
		if c is AcceptDialog and c.title == "Keyboard Shortcuts":
			c.hide()
	editor.open_play_settings()
	await _shot("13_play_settings")
	get_tree().quit()
