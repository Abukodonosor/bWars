## State, status/module chrome, undo/redo, saving and Play of editor_main.gd
## (split out to keep files short). Chain: editor_main_base.gd <-
## editor_main_dialogs.gd <- editor_main.gd; the scene points at editor_main.gd.
extends Control

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const Paths = preload("res://editor/core/paths.gd")
const JsonSchema = preload("res://editor/core/json_schema.gd")
const DataRepo = preload("res://editor/core/data_repo.gd")
const History = preload("res://editor/core/history.gd")
const MapEditor = preload("res://editor/map/map_editor.gd")
const MapData = preload("res://sim/map_data.gd")
const DataEditor = preload("res://editor/data/data_editor.gd")
const TechGraph = preload("res://editor/graph/tech_graph.gd")

enum Module { MAP, DATA, GRAPH }

const DEFAULT_MAP := "twin_hollows.json"

var repo: DataRepo
var data_history := History.new()
var map_editor: MapEditor
var data_editor: DataEditor
var tech_graph: TechGraph
var module: Module = Module.MAP

var _module_buttons: Array[Button] = []
var _stack: Control
var _undo_btn: Button
var _redo_btn: Button
var _status: Label
var _hover: Label
var _file_label: Label
var _problems_btn: Button
var _status_time := 0.0
var _play_settings := {"you": "ants", "ai": "spiders", "from_camera": true, "sandbox": true}
var _play_popup: PopupPanel
var _play_opts_btn: Button
var _confirm: ConfirmationDialog
var _pending_after_confirm: Callable


func _process(delta: float) -> void:
	if _status_time > 0.0:
		_status_time -= delta
		_status.modulate.a = clampf(_status_time / 1.5, 0.35, 1.0)


func show_status(text: String) -> void:
	_status.text = text
	_status_time = 6.0
	_status.modulate.a = 1.0


func set_module(m: int) -> void:
	module = m as Module
	map_editor.visible = module == Module.MAP
	data_editor.visible = module == Module.DATA
	tech_graph.visible = module == Module.GRAPH
	_module_buttons[m].button_pressed = true
	map_editor.view.rig.keyboard_enabled = module == Module.MAP
	if module == Module.GRAPH:
		tech_graph.refresh()
	elif module == Module.DATA:
		data_editor.refresh()
	_hover.text = ""
	_refresh_chrome()


func _history() -> History:
	return map_editor.doc.history if module == Module.MAP else data_history


func _refresh_chrome() -> void:
	var h := _history()
	_undo_btn.disabled = not h.can_undo()
	_redo_btn.disabled = not h.can_redo()
	_undo_btn.tooltip_text = "Undo %s  (Ctrl+Z)" % h.undo_label() if h.can_undo() else "Nothing to undo"
	_redo_btn.tooltip_text = "Redo %s  (Ctrl+Y)" % h.redo_label() if h.can_redo() else "Nothing to redo"
	var dirty := map_editor.is_dirty() if module == Module.MAP else repo.is_dirty()
	if module == Module.MAP:
		_file_label.text = "maps · %s%s" % [map_editor.file_label().trim_prefix("maps/"), "  ●" if dirty else ""]
		var n := map_editor.problem_count()
		_set_problems(n, "map")
	else:
		_file_label.text = "data/%s" % ("  ●  unsaved changes" if dirty else "  saved")
		var n := 0
		for t: String in DataRepo.EDITABLE:
			n += repo.invalid_ids(t).size()
		_set_problems(n, "record")
	var title := "Bug Wars Editor · %s%s" % [map_editor.doc.map.name if module == Module.MAP else "Game data", " *" if dirty else ""]
	if is_inside_tree() and get_window() != null:
		get_window().title = title


func _set_problems(n: int, noun: String) -> void:
	if n == 0:
		_problems_btn.text = "Valid"
		_problems_btn.icon = Icons.get_icon("check", 14, ETheme.OK)
		_problems_btn.add_theme_color_override("font_color", ETheme.OK)
	else:
		_problems_btn.text = "%d %s problem%s" % [n, noun, "" if n == 1 else "s"]
		_problems_btn.icon = Icons.get_icon("warning", 14, ETheme.WARN)
		_problems_btn.add_theme_color_override("font_color", ETheme.WARN)


func undo() -> void:
	if module == Module.MAP:
		map_editor.undo()
	elif data_history.undo():
		show_status("Undid: %s" % data_history.redo_label())
		data_editor.refresh()
		tech_graph.refresh()
	_refresh_chrome()


func redo() -> void:
	if module == Module.MAP:
		map_editor.redo()
	elif data_history.redo():
		show_status("Redid: %s" % data_history.undo_label())
		data_editor.refresh()
		tech_graph.refresh()
	_refresh_chrome()


# --- Saving ---

func save_current() -> void:
	if module == Module.MAP:
		if map_editor.doc.path.is_empty():
			save_map_as()
			return
		_save_map(map_editor.doc.path)
	else:
		save_data()


func _save_map(path: String) -> void:
	var problems := map_editor.problem_count()
	var err := map_editor.doc.save_file(path)
	if not err.is_empty():
		show_status(err)
		return
	show_status("Saved %s%s" % [Paths.relative(path), "" if problems == 0 else "  (with %d problem(s), see the Map tab)" % problems])
	_refresh_chrome()


func save_map_as() -> void:
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.current_dir = Paths.maps_dir()
	d.current_file = "%s.json" % map_editor.doc.map.id
	d.filters = PackedStringArray(["*.json ; Bug Wars map"])
	d.title = "Save Map As"
	d.file_selected.connect(func(p: String) -> void:
		var stem := p.get_file().get_basename()
		if MapData._is_id(stem) and stem != map_editor.doc.map.id:
			map_editor.doc.edit("Set map id", func() -> void: map_editor.doc.map.id = stem)
		_save_map(p)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered_ratio(0.6)


func save_data() -> void:
	var bad := 0
	for t: String in DataRepo.EDITABLE:
		bad += repo.invalid_ids(t).size()
	var res := repo.save()
	if not res["errors"].is_empty():
		show_status("Save failed: %s" % res["errors"][0])
		return
	data_history.mark_saved()
	var written: Array = res["written"]
	if written.is_empty():
		show_status("Data already saved")
	else:
		show_status("Saved %d data file(s): %s%s" % [written.size(), ", ".join(PackedStringArray(written.slice(0, 3))),
			"" if bad == 0 else "  ·  %d record(s) still have problems" % bad])
	_refresh_chrome()


# --- Play ---

const GAME_SCENE := "res://scenes/main.tscn"
const PLAYTEST_SCENE := "res://editor/playtest/playtest.tscn"


## The game client takes the same --map/--you/--ai arguments once it can
## start a match from a map (Agent C's client documents that usage line in
## game.gd). Until then Play falls back to the editor's own test scene.
static func client_supports_maps() -> bool:
	var script := "res://scripts/game.gd"
	return FileAccess.file_exists(script) and FileAccess.get_file_as_string(script).contains("--map=")

func open_play_settings() -> void:
	var w := 330
	var h := mini(int(_play_popup.get_contents_minimum_size().y) + 12, 320)
	var anchor := _play_opts_btn.global_position + Vector2(_play_opts_btn.size.x - w, _play_opts_btn.size.y + 6)
	_play_popup.popup(Rect2i(Vector2i(anchor), Vector2i(w, h)))


## Writes the current map to the user folder and launches the playtest scene
## in a new process, so a crash or a long match never costs editor state.
func play_from_here() -> void:
	var problems := map_editor.doc.problems(map_editor.data_ids())
	var blocking := problems.filter(func(p: String) -> bool: return not p.begins_with("only "))
	if not blocking.is_empty():
		set_module(Module.MAP)
		map_editor._tabs.current_tab = 2
		show_status("Fix the map problems before playing: %s" % blocking[0])
		return
	if repo.is_dirty():
		save_data()
	var test_path := Paths.user_dir().path_join("playtest_map.json")
	var f := FileAccess.open(test_path, FileAccess.WRITE)
	f.store_string(map_editor.doc.to_json())
	f.close()
	var scene := GAME_SCENE if client_supports_maps() else PLAYTEST_SCENE
	var args := PackedStringArray(["--path", Paths.client_dir(), scene, "--",
		"--map=%s" % test_path, "--you=%s" % _play_settings["you"], "--ai=%s" % _play_settings["ai"]])
	if _play_settings["sandbox"]:
		args.append("--sandbox")
	if _play_settings["from_camera"]:
		var p := map_editor.view.rig.position
		args.append("--focus=%.1f,%.1f" % [p.x, p.z])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		show_status("Could not start the test match")
	else:
		show_status("Test match started in the %s (%s vs AI %s)" % ["game client" if scene == GAME_SCENE else "editor test scene",
			_play_settings["you"], _play_settings["ai"]])
