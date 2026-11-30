## A group's portrait row in the centre panel, under the focused unit's
## stat block (selection_panel.gd): one tile per unit, or per type with a
## count badge when single tiles do not fit the row. Order from
## selection_order.gd (heroes, then tier; most hurt first inside a type).
## The focused unit's tile has a bright gold frame, its subgroup (Tab) a
## thin one, the rest are dimmed. Click a unit's tile: select that unit (its
## solo stats show); a type's tile keeps that type; Shift+click drops it,
## Ctrl+click takes all of that type on screen (game_picking.gd).
## Tiles are reused: refresh only rewrites their data, so no node churn.
extends VBoxContainer

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const IconLibrary = preload("icon_library.gd")
const SelectionOrder = preload("selection_order.gd")
const Badge = preload("unit_class_badge.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

## `ids` are the tile's units (one, or a whole grouped type).
signal tile_action(ids: Array[int], shift: bool, ctrl: bool)

const TILE := Vector2(36, 36)
const SEP := 4
const GOLD := Color("ffcf5a")
const RESORT := 0.5

var world: World
var _ids: Array[int] = []
var _active_type := ""
## The unit the panel's block shows: its tile gets the bright frame.
var focus_id := -1
var _tile := TILE
var _grid: GridContainer
var _resort := 0.0


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_grid = GridContainer.new()
	_grid.columns = 12
	_grid.add_theme_constant_override("h_separation", SEP)
	_grid.add_theme_constant_override("v_separation", SEP)
	add_child(_grid)


## Tile side (selection_panel.gd fits it under the details block).
func set_tile_size(v: Vector2) -> void:
	_tile = v
	for t in _grid.get_children():
		(t as Control).custom_minimum_size = v
	_relayout()


## Tiles that fit one row of the panel's width.
func capacity() -> int:
	var w := size.x if size.x > 0.0 else 400.0
	return maxi(1, floori((w + SEP) / (_tile.x + SEP)))


func set_selection(ids: Array[int], active: Array[int]) -> void:
	_ids = ids.duplicate()
	var a: Entity = world.get_entity(active[0]) if not active.is_empty() and world != null else null
	_active_type = a.type_id if a != null else ""
	_relayout()


## Per frame: header numbers and redraws; re-sorts by HP twice a second.
func update(delta: float) -> void:
	_resort -= delta
	if _resort <= 0.0:
		_resort = RESORT
		_relayout()
	for t in _grid.get_children():
		(t as Control).queue_redraw()


func _relayout() -> void:
	if world == null:
		return
	var groups := SelectionOrder.groups(world, _ids)
	var tiles: Array = []  # [type, ids]
	var cap := capacity()
	_grid.columns = cap
	var grouped := _ids.size() > cap
	for g: Array in groups:
		if grouped:
			tiles.append(g)
		else:
			for id: int in g[1]:
				tiles.append([g[0], [id] as Array[int]])
	tiles.resize(mini(tiles.size(), cap))
	while _grid.get_child_count() < tiles.size():
		_grid.add_child(_new_tile())
	for i in _grid.get_child_count():
		var b: Button = _grid.get_child(i)
		b.visible = i < tiles.size()
		if b.visible:
			b.set_meta("type", tiles[i][0])
			b.set_meta("ids", tiles[i][1])
			b.tooltip_text = "%s%s" % [_name(tiles[i][0]), "  x%d" % tiles[i][1].size() if grouped else
				"\nClick: select it   Shift: drop   Ctrl: all on screen"]


func _new_tile() -> Button:
	var b := Button.new()
	b.theme_type_variation = &"TileButton"
	b.custom_minimum_size = _tile
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("ids", [] as Array[int])
	b.gui_input.connect(_on_tile_input.bind(b))
	b.draw.connect(_draw_tile.bind(b))
	return b


func _draw_tile(b: Button) -> void:
	var ids: Array[int] = b.get_meta("ids")
	var e: Entity = world.get_entity(ids[0]) if not ids.is_empty() else null
	if e == null:
		return
	var box := Rect2(Vector2.ZERO, b.size)
	var tex := IconLibrary.icon(e.type_id)
	if tex != null:
		b.draw_texture_rect(tex, box.grow(-4), false)
	else:
		b.draw_circle(b.size / 2.0, 13.0, EntityViews.player_color(e.owner).darkened(0.2))
	var hp := 0.0
	for id in ids:
		hp += SelectionOrder._hp_frac(world, id)
	hp /= ids.size()
	var r := Rect2(5, b.size.y - 8, b.size.x - 10, 4)
	b.draw_rect(r, Color(0, 0, 0, 0.75))
	b.draw_rect(Rect2(r.position, Vector2(r.size.x * hp, r.size.y)),
		Color("4fd64a") if hp > 0.6 else (Color("e8c63a") if hp > 0.3 else Color("e0402f")))
	Badge.draw(b, box, Badge.classify(world.data, e.type_id), 4.5)
	var font := b.get_theme_default_font()
	if ids.size() > 1:
		b.draw_rect(Rect2(2, 2, 22, 14), Color(0, 0, 0, 0.7))
		b.draw_string(font, Vector2(2, 13), "%d" % ids.size(), HORIZONTAL_ALIGNMENT_CENTER, 22, 12, GOLD)
	if ids.has(focus_id):
		b.draw_rect(box.grow(-1), Color.WHITE.lerp(GOLD, 0.4), false, 3.0)
	elif e.type_id == _active_type:
		b.draw_rect(box.grow(-1), GOLD, false, 1.5)
	else:
		b.draw_rect(box, Color(0, 0, 0, 0.45))


func _on_tile_input(event: InputEvent, b: Button) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		tile_action.emit((b.get_meta("ids") as Array[int]).duplicate(), mb.shift_pressed, mb.ctrl_pressed)
		accept_event()


func _name(type_id: String) -> String:
	if world.data.units.has(type_id):
		return world.data.units[type_id].name
	if world.data.buildings.has(type_id):
		return world.data.buildings[type_id].name
	return type_id.capitalize()
