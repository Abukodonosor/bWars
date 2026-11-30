## Evolve side panel (E, the HUD's Evolve button, or the card's Evolve page):
## docked on the right edge between the top bar and the bottom HUD, it slides
## in and shows the selection's evolutions as a talent tree, tiers in rows
## from the current form down to the final forms (evolve_tree_model.gd).
## Ready nodes glow gold; click one to evolve at the nearest building
## (shift-click queues), locked ones say why on hover. Refreshes a few times
## a second and rebuilds only when the model's signature changed.
extends PanelContainer

const Model = preload("evolve_tree_model.gd")
const EvolveNode = preload("evolve_node.gd")
const IconLibrary = preload("icon_library.gd")
const ComboGuide = preload("res://scripts/techmap/combo_guide.gd")

signal evolve_requested(mutation_id: String, shift: bool)
signal tech_map_requested

const WIDTH := 372.0
const MARGIN := 8.0
const ROW_GAP := 26.0
const COL_GAP := 8.0
const REFRESH := 0.25
const NodeFrame = preload("res://scripts/techmap/node_frame.gd")
const EdgeCanvas = preload("res://scripts/techmap/edge_canvas.gd")
const LINK := EdgeCanvas.LINE
const LINK_READY := EdgeCanvas.PATH

var world
var local_player := 0
var species := ""
var selection: Array[int] = []
var _open := false
var _sig := ""
var _age := 0.0
var _tween: Tween
var _icon: TextureRect
var _title: Label
var _hint: Label
var _canvas: TreeCanvas
var _pool: Array = []


class TreeCanvas extends Control:
	var links: Array = []

	func _draw() -> void:
		for l: Array in links:
			var a: Rect2 = l[0]
			var b: Rect2 = l[1]
			# Same line language as the Race Tech Map: rounded elbow, arrowhead.
			var pts := NodeFrame.elbow(Vector2(a.get_center().x, a.end.y), Vector2(b.get_center().x, b.position.y))
			draw_polyline(pts, l[2], 2.0, true)
			NodeFrame.arrow(self, pts[pts.size() - 1], pts[pts.size() - 2], l[2], 4.5)


func _ready() -> void:
	name = "EvolvePanel"
	theme_type_variation = &"HudFrame"
	anchor_left = 1.0
	anchor_right = 1.0
	offset_top = 64.0
	_place(false)
	visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(52, 52)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	head.add_child(_icon)
	_title = Label.new()
	_title.theme_type_variation = &"TitleLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_title)
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "Close (E)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: set_open(false))
	head.add_child(close)
	_hint = Label.new()
	_hint.theme_type_variation = &"MutedLabel"
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.clip_text = true
	_hint.custom_minimum_size.x = WIDTH - 24.0
	col.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_canvas = TreeCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_canvas)
	var tech := Button.new()
	tech.text = "Race Tech Map  (Shift+T)"
	tech.focus_mode = Control.FOCUS_NONE
	tech.pressed.connect(func() -> void: tech_map_requested.emit())
	col.add_child(tech)


func is_open() -> bool:
	return _open


func toggle() -> void:
	set_open(not _open)


func set_open(on: bool) -> void:
	if on == _open:
		return
	_open = on
	_sig = ""
	if on:
		visible = true
		refresh()
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "offset_left", -WIDTH - MARGIN if on else 0.0, 0.18)
	_tween.parallel().tween_property(self, "offset_right", -MARGIN if on else WIDTH, 0.18)
	if not on:
		_tween.tween_callback(func() -> void: visible = false)


## Bottom edge above the bottom HUD (hud.gd passes the bar's top).
func fit_above(bottom_y_from_bottom: float) -> void:
	anchor_bottom = 1.0
	offset_bottom = -bottom_y_from_bottom - MARGIN


func set_selection(ids: Array[int]) -> void:
	selection = ids.duplicate()
	_sig = ""
	if _open:
		refresh()


func _place(on: bool) -> void:
	offset_left = -WIDTH - MARGIN if on else 0.0
	offset_right = -MARGIN if on else WIDTH


func _process(delta: float) -> void:
	if not _open:
		return
	_age += delta
	if _age >= REFRESH:
		_age = 0.0
		refresh()


func refresh() -> void:
	if world == null:
		return
	var m: Dictionary = Model.build(world, local_player, selection, species)
	var sig := Model.signature(m)
	if sig == _sig:
		return
	_sig = sig
	_layout(m)


func _layout(m: Dictionary) -> void:
	for n in _pool:
		n.visible = false
	_canvas.links = []
	if m.is_empty():
		_title.text = "Evolve"
		_hint.text = "Select your units to see their evolutions."
		_icon.texture = null
		_canvas.custom_minimum_size = Vector2.ZERO
		_canvas.queue_redraw()
		return
	_title.text = "%s%s" % [m["name"], "  ×%d" % m["count"] if int(m["count"]) > 1 else ""]
	_hint.text = "Gold: evolve now · click to start, shift-click to queue"
	# The combo hint (data/combos): full text on hover, the line stays clipped.
	var combos := ComboGuide.works_with(str(m["type"]), func(id: String) -> String:
		return str(world.data.units[id].name) if world.data.units.has(id) else id)
	if not combos.is_empty():
		_hint.text = combos
	_hint.tooltip_text = combos
	_hint.mouse_filter = Control.MOUSE_FILTER_PASS
	_icon.texture = IconLibrary.icon_sized(m["type"], "", "normal", 52) if IconLibrary.has_icon(m["type"]) else null
	var rects := {}
	var used := 0
	var y := 0.0
	var inner := WIDTH - 24.0
	for tier: Array in m["tiers"]:
		var w := tier.size() * EvolveNode.SIZE.x + (tier.size() - 1) * COL_GAP
		var x := maxf(0.0, (inner - w) / 2.0)
		for n: Dictionary in tier:
			var b := _node_at(used)
			used += 1
			b.configure(n, world.data, m["type"])
			b.position = Vector2(x, y)
			b.visible = true
			rects[n["key"]] = Rect2(b.position, EvolveNode.SIZE)
			x += EvolveNode.SIZE.x + COL_GAP
		y += EvolveNode.SIZE.y + ROW_GAP
	for l: Array in m["links"]:
		if rects.has(l[0]) and rects.has(l[1]):
			var is_ready := _ready_key(m, l[1])
			_canvas.links.append([rects[l[0]], rects[l[1]], LINK_READY if is_ready else LINK])
	_canvas.custom_minimum_size = Vector2(inner, y)
	_canvas.queue_redraw()


func _node_at(i: int) -> Button:
	while _pool.size() <= i:
		var b := EvolveNode.new()
		b.gui_input.connect(_on_node_input.bind(b))
		_canvas.add_child(b)
		_pool.append(b)
	return _pool[i]


func _on_node_input(event: InputEvent, b: Button) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if b.node.get("state", "") == "ready":
		evolve_requested.emit(str(b.node["mutation"]), mb.shift_pressed)
		accept_event()


static func _ready_key(m: Dictionary, key: String) -> bool:
	for tier: Array in m["tiers"]:
		for n: Dictionary in tier:
			if n["key"] == key:
				return n["state"] == "ready"
	return false
