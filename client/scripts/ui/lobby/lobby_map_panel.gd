## Left lobby panel: the map preview (MapPreview minimap) with numbered start
## locations coloured by the slot standing there, and the map's name, size,
## player count, description and author.
extends VBoxContainer

const MapPreview = preload("res://scripts/ui/map_preview.gd")
const Palette = preload("res://scripts/ui/lobby/lobby_palette.gd")
const MatchSlots = preload("res://sim/match_slots.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

const SIDE := 210.0

var preview: TextureRect
var info: Label
var _overlay: Control
## Start positions as fractions of the map (index = map start location).
var _starts: Array[Vector2] = []
## Start index -> colour index of the slot on it (auto slots guessed in order).
var _taken := {}


func _init() -> void:
	add_theme_constant_override("separation", 8)
	var frame := PanelContainer.new()
	add_child(frame)
	preview = TextureRect.new()
	preview.custom_minimum_size = Vector2(SIDE, SIDE)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(preview)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_starts)
	frame.add_child(_overlay)
	info = Style.text("", true, 14)
	info.custom_minimum_size.x = SIDE
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info)


## Shows `entry` (a menu_choices map entry: id, label, path, players).
func show_map(entry: Dictionary) -> void:
	var path := str(entry.get("path", ""))
	preview.texture = MapPreview.texture(path) if not path.is_empty() else null
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if not path.is_empty() else null
	_starts.clear()
	var d: Dictionary = j if j is Dictionary else {}
	var w := float(d.get("width", 64)) * float(d.get("cell_size", 2.0))
	var h := float(d.get("height", 64)) * float(d.get("cell_size", 2.0))
	var starts: Array = d.get("start_locations", [])
	starts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["player"]) < int(b["player"]))
	for s: Dictionary in starts:
		_starts.append(Vector2(float(s["x"]) / w, float(s["y"]) / h))
	info.text = "%s\n%dx%d  ·  %d players\n%s\nby %s" % [str(entry.get("label", "")), int(d.get("width", 0)),
		int(d.get("height", 0)), starts.size(), str(d.get("description", "")), str(d.get("author", "unknown"))]
	_overlay.queue_redraw()


## Colours the start numbers by slot (fixed starts exact, auto ones in the
## order the sim fills them).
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


func _draw_starts() -> void:
	var font := get_theme_default_font()
	var sz := _overlay.size
	for i in _starts.size():
		var p := _starts[i] * sz
		var col := Palette.color(int(_taken[i])) if _taken.has(i) else Color(0.2, 0.2, 0.2)
		_overlay.draw_circle(p, 10.0, Color.BLACK)
		_overlay.draw_circle(p, 8.5, col)
		_overlay.draw_string_outline(font, p + Vector2(-4, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color.BLACK)
		_overlay.draw_string(font, p + Vector2(-4, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
