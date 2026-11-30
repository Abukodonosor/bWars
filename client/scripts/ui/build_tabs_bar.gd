## Icon tabs over the command card while it shows the Build page: Supply,
## Mutation, Base, Hero (build_menu.gd), each with its glyph and category
## colour (building_roles.gd) and its purpose in the tooltip. The open
## tab has a gold frame; tabs without a building for this worker are dim.
extends HBoxContainer

const BuildMenu = preload("build_menu.gd")
const BuildingRoles = preload("building_roles.gd")
const GameData = preload("res://sim/game_data.gd")

const H := 26.0

var g: Node
var _frame: Control
var _buttons: Array[Button] = []
var _t := 0.0


static func attach(game: Node) -> Control:
	var b := new()
	b.g = game
	b._frame = game.hud.get_node("%CardFrame")
	game.hud.get_node("Root").add_child(b)
	return b


func _ready() -> void:
	name = "BuildTabs"
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	for i in BuildMenu.TABS.size():
		var b := Button.new()
		b.name = BuildMenu.TABS[i]
		b.text = "     " + BuildMenu.TABS[i]
		b.tooltip_text = "%s: %s" % [BuildMenu.TABS[i], BuildMenu.PURPOSES[i]]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, H)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", BuildingRoles.category_color(BuildMenu.TABS[i]))
		b.pressed.connect(func() -> void: open_tab(i))
		b.draw.connect(func() -> void: _paint(b, i))
		add_child(b)
		_buttons.append(b)


func open_tab(i: int) -> void:
	var card = g.hud.command_card
	card._build_tab = i
	card.refresh()
	_t = 0.0


func _paint(b: Button, i: int) -> void:
	BuildingRoles.draw(b, Rect2(5, 5, H - 10, H - 10), BuildMenu.TAB_ROLES[i], b.disabled)
	if i == g.hud.command_card._build_tab and g.hud.command_card.page() == "build":
		b.draw_rect(Rect2(Vector2.ZERO, b.size), Color("ffcf5a"), false, 2.0)


func _process(delta: float) -> void:
	var card = g.hud.command_card
	visible = card.page() == "build"
	if not visible:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		var all: Array = card._buildable()
		for i in _buttons.size():
			var typed: Array[GameData.BuildingDef] = []
			typed.assign(all)
			_buttons[i].disabled = BuildMenu.on_tab(typed, i, g.world.data).is_empty()
			_buttons[i].queue_redraw()
	if _frame != null:
		var r := _frame.get_global_rect()
		position = Vector2(r.position.x, r.position.y - size.y - 2.0)
