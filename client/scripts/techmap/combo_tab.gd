## The Tech Map "Combos" tab: for the picked race, each combo as a row of step
## icons joined by arrows, with what it does and how to counter it. A header
## toggle switches between the tree and this list (techmap_view installs it).
extends ScrollContainer

const GameData = preload("res://sim/game_data.gd")
const Guide = preload("combo_guide.gd")
const Icons = preload("res://scripts/ui/icon_library.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

const ICON_PX := 44
const MUTED := Color("a8906a")

var data: GameData
var _list: VBoxContainer
var _tree: Control
var _toggle: Button


## Adds the tab under `tree` (the map body) in `col` and a toggle to `header`.
static func install(view, col: VBoxContainer, tree: Control, header: HBoxContainer) -> void:
	var tab := new()
	tab.data = view.data
	tab._tree = tree
	tab.visible = false
	tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(tab)
	col.move_child(tab, tree.get_index() + 1)
	tab._toggle = Style.button("Combos", tab.toggle, false, "Unit combos of this race (oil + fire, carry + taunt...)")
	header.add_child(tab._toggle)
	header.move_child(tab._toggle, 2)
	view.side_shown.connect(tab.show_race)


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 14)
	add_child(_list)


func toggle() -> void:
	visible = not visible
	_tree.visible = not visible
	_toggle.text = "Tree" if visible else "Combos"


func show_race(faction: String) -> void:
	if _list == null:
		return
	for c in _list.get_children():
		c.queue_free()
	var combos := Guide.for_race(faction)
	if combos.is_empty():
		_list.add_child(Style.text("No combos listed for this race yet.", true))
	for c: Dictionary in combos:
		_list.add_child(_combo_row(c))


func _combo_row(c: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_child(Style.heading(str(c["name"])))
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 8)
	var first := true
	for s: Dictionary in c["steps"]:
		if not first:
			var arrow := Label.new()
			arrow.text = "→"
			arrow.add_theme_font_size_override("font_size", 26)
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			steps.add_child(arrow)
		first = false
		steps.add_child(_step(s))
	box.add_child(steps)
	box.add_child(_wrapped(str(c["description"]), false))
	box.add_child(_wrapped("Result: " + str(c["result"]), false))
	box.add_child(_wrapped("Counter: " + str(c["counter"]), true))
	return box


func _step(s: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(96, 0)
	var unit: String = s["unit"]
	var ab: String = s.get("ability", "")
	var tex := TextureRect.new()
	tex.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var icon_id := ab if not ab.is_empty() and Icons.has_icon(ab) else unit
	tex.texture = Icons.icon_sized(icon_id, Icons.kind_of(icon_id), "normal", ICON_PX)
	tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(tex)
	var role := Label.new()
	role.text = str(Guide.ROLE_NAMES.get(s["role"], s["role"]))
	role.add_theme_font_size_override("font_size", 12)
	role.add_theme_color_override("font_color", MUTED)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(role)
	var name_ := Label.new()
	name_.text = _name(unit) + ("\n" + _ability_name(ab) if not ab.is_empty() else "")
	name_.add_theme_font_size_override("font_size", 13)
	name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_)
	v.tooltip_text = str(s.get("note", ""))
	return v


func _wrapped(t: String, muted: bool) -> Label:
	var l := Style.text(t, muted)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _name(unit: String) -> String:
	var u = data.units.get(unit) if data != null else null
	return (u as GameData.UnitDef).name if u != null else unit


func _ability_name(ab: String) -> String:
	var a = data.abilities.get(ab) if data != null else null
	return (a as GameData.AbilityDef).name if a != null else ab
