## Plays the scripted demo tour (sim/demo_tour.gd + tools/demo_script.json)
## in the real client: the sim side issues Commands, this node adds the
## smooth camera and the caption strip at the bottom. Esc skips (game.gd).
extends CanvasLayer

const DemoTour = preload("res://sim/demo_tour.gd")
const Entity = preload("res://sim/entity.gd")

const SCRIPT_PATH := "../tools/demo_script.json"
## Camera catch-up rate (1/s): higher snaps faster.
const CAMERA_RATE := 2.2
## Real seconds the last caption stays up before returning to the menu.
const OUTRO_SECONDS := 4.0

var game: Node
var tour: DemoTour
var caption: Label
var _cam := Vector2.INF
var _outro := -1.0


static func read_script() -> Dictionary:
	var path := ProjectSettings.globalize_path("res://").path_join(SCRIPT_PATH).simplify_path()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


func setup(g: Node, script: Dictionary) -> void:
	game = g
	tour = DemoTour.new(g.world, script)
	layer = 5
	var strip := PanelContainer.new()
	strip.theme_type_variation = &"HudFrame"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip.anchor_left = 0.15
	strip.anchor_right = 0.85
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_top = -250
	strip.offset_bottom = -200
	add_child(strip)
	caption = Label.new()
	caption.name = "Caption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 20)
	strip.add_child(caption)
	var hint := Label.new()
	hint.text = "DEMO   Esc: skip"
	hint.theme_type_variation = &"MutedLabel"
	hint.position = Vector2(16, 60)
	add_child(hint)


func before_step() -> void:
	tour.update()


func after_step(events: Array) -> void:
	tour.on_events(events)


func _process(delta: float) -> void:
	if tour == null:
		return
	caption.text = tour.caption
	while not tour.ui_cues.is_empty():
		_cue(tour.ui_cues.pop_front())
	var p: Variant = tour.camera_point()
	if p != null:
		var target: Vector2 = p
		_cam = target if _cam == Vector2.INF else _cam.lerp(target, 1.0 - exp(-CAMERA_RATE * delta))
		game.camera_rig.focus(Vector3(_cam.x, 0, _cam.y))
	if tour.done():
		if _outro < 0.0:
			_outro = OUTRO_SECONDS
			for n in tour.notes:
				print("demo tour: ", n)
		_outro -= delta
		if _outro <= 0.0 and is_inside_tree():
			game._back_to_menu()
			_outro = INF


## Client-only tour cues (sim/demo_tour.gd ui_cues): the selection, the
## Evolve side panel and Tab subgroups, shown as a player would see them.
func _cue(c: Dictionary) -> void:
	var ids: Array = c.get("ids", [])
	var sel: Object = game.get("selection")
	var panel: Object = game.get("evolve_panel")
	match str(c.get("ui", "")):
		"select", "evolve_panel":
			if sel != null and not ids.is_empty():
				var picked: Array[Entity] = []
				for id: int in ids:
					var e: Entity = game.world.get_entity(id)
					if e != null:
						picked.append(e)
				sel.call("box", picked, false)
			if str(c["ui"]) == "evolve_panel" and panel != null:
				panel.call("set_open", true)
		"close_panel":
			if panel != null:
				panel.call("set_open", false)
		"tab":
			if sel != null:
				sel.call("cycle_subgroup")
