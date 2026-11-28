## Tiny gold up-arrow in the portrait's top-right corner when the selected own
## unit can evolve right now (the evolve options live in the Evolve side
## panel, E). Checks twice a second; never takes the mouse.
extends Control

const EvolutionText = preload("evolution_logic.gd")
const GOLD := Color("ffcf5a")

var world
var player := 0
var unit_id := -1
var _age := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -24
	offset_top = 4
	offset_right = -4
	offset_bottom = 26
	visible = false


func _process(delta: float) -> void:
	_age += delta
	if _age < 0.5:
		return
	_age = 0.0
	var on := false
	if world != null and unit_id >= 0:
		var e = world.get_entity(unit_id)
		var ids: Array[int] = [unit_id]
		on = e != null and e.is_unit() and e.owner == player and not EvolutionText.ready_ids(world, player, ids).is_empty()
	if on != visible:
		visible = on


func _draw() -> void:
	var w := size.x
	var pts := PackedVector2Array([Vector2(w / 2.0, 1), Vector2(w - 1, w / 2.0), Vector2(w * 0.68, w / 2.0),
		Vector2(w * 0.68, size.y - 1), Vector2(w * 0.32, size.y - 1), Vector2(w * 0.32, w / 2.0), Vector2(1, w / 2.0)])
	draw_colored_polygon(pts, GOLD)
	pts.append(pts[0])
	draw_polyline(pts, Color(0, 0, 0, 0.85), 1.5, true)
