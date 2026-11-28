## The framed map thumbnail (MapPreview minimap) with numbered start
## locations coloured by the slot standing there. Clicking a number emits
## start_clicked(index) so the screen can put the selected slot there.
## Also keeps the parsed map header for the info plate.
extends PanelContainer

const MapPreview = preload("res://scripts/ui/map_preview.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")
const MatchSlots = preload("res://sim/match_slots.gd")
const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")

signal start_clicked(index: int)

const SIDE := 200.0
const HIT := 14.0

var preview: TextureRect
## The map file's fields (name, width, author, description, ...).
var header: Dictionary = {}
var _overlay: Control
## Start positions as fractions of the map (index = map start location).
var _starts: Array[Vector2] = []
## Start index -> colour index of the slot on it (auto slots guessed in order).
var _taken := {}


func _init() -> void:
	add_theme_stylebox_override("panel", LT.box(Color.BLACK, Color("8a6a2a"), 2, 4, 4))
	preview = TextureRect.new()
	preview.custom_minimum_size = Vector2(SIDE, SIDE)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_SCALE
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(preview)
	_overlay = Control.new()
	_overlay.draw.connect(_draw_starts)
	_overlay.gui_input.connect(_on_input)
	_overlay.tooltip_text = "Click a number to put the selected slot there"
	add_child(_overlay)


## Shows `entry` (a menu_choices map entry: id, label, path, players).
func show_map(entry: Dictionary) -> void:
	var path := str(entry.get("path", ""))
	preview.texture = MapPreview.texture(path) if not path.is_empty() else null
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if not path.is_empty() else null
	header = j if j is Dictionary else {}
	_starts.clear()
	var w := float(header.get("width", 64)) * float(header.get("cell_size", 2.0))
	var h := float(header.get("height", 64)) * float(header.get("cell_size", 2.0))
	var starts: Array = header.get("start_locations", [])
	starts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["player"]) < int(b["player"]))
	for s: Dictionary in starts:
		_starts.append(Vector2(float(s["x"]) / w, float(s["y"]) / h))
	_overlay.queue_redraw()


## Colours the numbers by slot: fixed starts exactly, auto ones in the order
## the sim fills them (MatchSlots.resolve).
func show_slots(slots: Array) -> void:
	_taken.clear()
	var act := MatchSlots.active(slots)
	for s: Dictionary in act:
		if int(s.get("start_location", -1)) >= 0:
			_taken[int(s["start_location"])] = int(s.get("colour", 0))
	var next := 0
	for s: Dictionary in act:
		if int(s.get("start_location", -1)) < 0:
			while _taken.has(next):
				next += 1
			_taken[next] = int(s.get("colour", 0))
	_overlay.queue_redraw()


func _on_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	for i in _starts.size():
		if (_starts[i] * _overlay.size).distance_to(e.position) <= HIT:
			start_clicked.emit(i)
			return


func _draw_starts() -> void:
	var font := get_theme_default_font()
	for i in _starts.size():
		var p := _starts[i] * _overlay.size
		var col := Palette.color(int(_taken[i])) if _taken.has(i) else Color(0.25, 0.25, 0.25)
		_overlay.draw_circle(p, 11.0, Color.BLACK)
		_overlay.draw_circle(p, 9.5, col)
		var t := str(i + 1)
		var off := Vector2(-font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x / 2.0, 5)
		_overlay.draw_string_outline(font, p + off, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
		_overlay.draw_string(font, p + off, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
