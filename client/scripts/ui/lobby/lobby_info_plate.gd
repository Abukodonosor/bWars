## The info plate beside the map thumbnail: GAME NAME, HOST, PLAYERS n/m,
## MAP (size), AUTHOR and the map description, gold keys over plain values.
extends VBoxContainer

const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")
const MatchSlots = preload("res://sim/match_slots.gd")

const WIDTH := 270.0

var _grid: GridContainer
var _desc: Label


func _init() -> void:
	custom_minimum_size.x = WIDTH
	add_theme_constant_override("separation", 6)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 12)
	add_child(_grid)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size.x = WIDTH
	_desc.add_theme_font_size_override("font_size", LT.SMALL)
	_desc.add_theme_color_override("font_color", Color("c9b48a"))
	add_child(_desc)


## `header`: the map file's fields; `entry`: the menu map entry.
func show_info(entry: Dictionary, header: Dictionary, slots: Array) -> void:
	for c in _grid.get_children():
		c.queue_free()
	var host := "Player 1"
	for s: Dictionary in slots:
		if s["kind"] == "human":
			host = str(s["name"])
			break
	var rows := [["Game name", "%s's game" % host], ["Host", host + " (this computer)"],
		["Players", "%d / %d" % [MatchSlots.active(slots).size(), slots.size()]],
		["Map", "%s  ·  %dx%d" % [str(entry.get("label", "")), int(header.get("width", 0)), int(header.get("height", 0))]],
		["Author", str(header.get("author", "unknown"))]]
	for r: Array in rows:
		_grid.add_child(LT.caps(r[0]))
		var v := Label.new()
		v.text = r[1]
		v.clip_text = true
		v.custom_minimum_size.x = WIDTH - 120
		_grid.add_child(v)
	_desc.text = str(header.get("description", ""))
