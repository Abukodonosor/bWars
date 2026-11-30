## A building's production queue as a row of max_queue slots (10 once
## Agent BC's rules raise it; order_actions.max_queue): the unit icon in each
## used slot, a progress fill on the first, a small red x on hover. Right-
## click or the x cancels that slot. Shown under the details of a selected
## own building that trains units. Shift+click on a train button queues 5,
## Ctrl+Shift+click fills the queue (order_actions.train_many).
extends HBoxContainer

const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")
const OrderActions = preload("res://scripts/order_actions.gd")
const CommandCard = preload("res://scripts/ui/command_card.gd")

const SIDE := 26.0
const GOLD := Color("c9a24a")

var g: Node
var building_id := -1
var _slots: Array[Panel] = []
var _t := 0.0


static func attach(game: Node) -> Control:
	var q := new()
	q.g = game
	game.hud.selection_panel.info_column.add_child(q)
	return q


func _ready() -> void:
	name = "QueueRow"
	add_theme_constant_override("separation", 3)
	visible = false


func _building() -> Entity:
	var act: Array[int] = g.selection.active_ids()
	if act.size() != 1:
		return null
	var e: Entity = g.world.get_entity(act[0])
	if e == null or e.kind != Entity.Kind.BUILDING or e.owner != g.LOCAL_PLAYER or e.constructing:
		return null
	var d: GameData.BuildingDef = g.world.data.buildings[e.type_id]
	return e if not d.produces.is_empty() else null


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var b := _building()
	visible = b != null
	if b == null:
		return
	building_id = b.id
	var n := OrderActions.max_queue(g.world)
	while _slots.size() < n:
		_slots.append(_make_slot(_slots.size()))
	for i in _slots.size():
		_fill(_slots[i], b, i, i < n)


func _make_slot(i: int) -> Panel:
	var p := Panel.new()
	p.name = "Slot%d" % i
	p.custom_minimum_size = Vector2(SIDE, SIDE)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.03, 0.02, 0.85)
	sb.border_color = Color(GOLD, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	p.add_theme_stylebox_override("panel", sb)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(icon)
	var fill := ColorRect.new()
	fill.name = "Progress"
	fill.color = Color(1.0, 0.85, 0.3, 0.35)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(fill)
	var x := Button.new()
	x.name = "X"
	x.text = "✕"
	x.flat = true
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 10)
	x.add_theme_color_override("font_color", Color("ff5a48"))
	x.position = Vector2(SIDE - 13, -3)
	x.size = Vector2(14, 14)
	x.visible = false
	x.pressed.connect(func() -> void: cancel(i))
	p.add_child(x)
	p.mouse_entered.connect(func() -> void: x.visible = (p.get_node("Icon") as TextureRect).texture != null)
	p.mouse_exited.connect(func() -> void: x.visible = false)
	p.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			cancel(i)
			p.accept_event())
	add_child(p)
	return p


func _fill(p: Panel, b: Entity, i: int, shown: bool) -> void:
	p.visible = shown
	var icon: TextureRect = p.get_node("Icon")
	var fill: ColorRect = p.get_node("Progress")
	var used := i < b.production.size()
	icon.texture = IconLibrary.icon(b.production[i]) if used else null
	var frac := 0.0
	if used and i == 0:
		var ud: GameData.UnitDef = g.world.data.units[b.production[0]]
		frac = clampf(float(b.production_timer) / maxf(1.0, ud.build_ticks), 0.0, 1.0)
	fill.position = Vector2(0, SIDE * (1.0 - frac))
	fill.size = Vector2(SIDE, SIDE * frac)
	if used:
		var ud: GameData.UnitDef = g.world.data.units[b.production[i]]
		p.tooltip_text = "%s%s\nRight-click or x: cancel (refund %s)" % [ud.name, " (training)" if i == 0 else "",
			CommandCard.cost_text(ud.cost)]
	else:
		p.tooltip_text = "Empty slot. Shift+click a unit: queue 5, Ctrl+Shift+click: fill the queue"


func cancel(i: int) -> void:
	var b: Entity = g.world.get_entity(building_id)
	if b != null and i < b.production.size():
		g.actions.dispatch("cancel_slot", "%d:%d" % [b.id, i])
