## Match setup's map column: the maps the rules allow as a list, a drawn
## minimap of the picked one (map_preview.gd), and its size, player count
## and description. Emits changed() when the pick changes.
extends VBoxContainer

const Style = preload("res://scripts/ui/menu_style.gd")
const MapPreview = preload("res://scripts/ui/map_preview.gd")

signal changed

var maps: Array = []
var list: ItemList
var preview: TextureRect
var info: Label


func _init() -> void:
	name = "MapPicker"
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(Style.heading("Map"))
	list = ItemList.new()
	list.name = "MapList"
	list.custom_minimum_size = Vector2(0, 120)
	list.auto_height = false
	list.focus_mode = Control.FOCUS_ALL
	list.item_selected.connect(func(_i: int) -> void: _show())
	add_child(list)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)
	var frame := PanelContainer.new()
	frame.theme_type_variation = &"InsetPanel"
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(frame)
	preview = TextureRect.new()
	preview.name = "Preview"
	preview.custom_minimum_size = Vector2(200, 200)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(preview)
	info = Style.text("", true, 16)
	info.name = "MapInfo"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size.x = 180
	row.add_child(info)


## Shows `entries` (menu_choices map dicts), keeping the pick by id.
func set_maps(entries: Array, prefer_id: String = "") -> void:
	var keep := prefer_id if not prefer_id.is_empty() else str(selected().get("id", ""))
	maps = entries
	list.clear()
	var pick := 0
	for i in maps.size():
		var m: Dictionary = maps[i]
		list.add_item("%s   (%d players)" % [m["label"], int(m["players"])])
		if m["id"] == keep or (keep.is_empty() and m["id"] == "twin_hollows"):
			pick = i
	if not maps.is_empty():
		list.select(pick)
	else:
		list.add_item("No maps found")
		list.set_item_disabled(0, true)
		list.set_item_selectable(0, false)
	_show()


func selected() -> Dictionary:
	if maps.is_empty() or list == null:
		return {}
	var s := list.get_selected_items()
	return maps[s[0]] if not s.is_empty() and s[0] < maps.size() else {}


func _show() -> void:
	var m := selected()
	if m.is_empty():
		preview.texture = null
		info.text = "No maps found (or none fits these options)."
	else:
		preview.texture = MapPreview.texture(str(m["path"]))
		info.text = str(m["info"])
	changed.emit()
