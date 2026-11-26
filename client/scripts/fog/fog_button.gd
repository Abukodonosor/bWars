## The minimap's eye button: toggles fog of war (map reveal) in vs-bot and
## sandbox matches, or the vision range overlay where reveal is not allowed.
## Drawn in code (an open eye = fog on, a struck-through eye = fog off), so it
## needs no icon asset. The game connects `toggled_fog` and calls refresh().
extends Button

signal toggled_fog

const SIZE := Vector2(24, 24)
const ON_COLOR := Color("e8d6a0")
const OFF_COLOR := Color("ff8a5a")
const DISABLED_COLOR := Color(0.5, 0.5, 0.5)

## {"on", "enabled", "tip"} from FogView.button_state().
var state := {"on": true, "enabled": true, "tip": "Fog of war"}


func _init() -> void:
	name = "FogButton"
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_NONE
	flat = false
	tooltip_text = "Fog of war"
	pressed.connect(func() -> void: toggled_fog.emit())


func refresh(new_state: Dictionary) -> void:
	if new_state == state:
		return
	state = new_state
	tooltip_text = str(state.get("tip", "Fog of war"))
	disabled = not bool(state.get("enabled", true))
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var col := DISABLED_COLOR if disabled else (ON_COLOR if state.get("on", true) else OFF_COLOR)
	var w := size.x * 0.38
	var h := size.y * 0.22
	# Almond eye outline from two arcs, then the iris.
	var pts := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		pts.append(c + Vector2(lerpf(-w, w, t), -sin(t * PI) * h))
	for i in range(1, 12):
		var t := float(i) / 12.0
		pts.append(c + Vector2(lerpf(w, -w, t), sin(t * PI) * h))
	pts.append(pts[0])
	draw_polyline(pts, col, 1.6, true)
	draw_circle(c, h * 0.75, col)
	draw_circle(c, h * 0.3, Color(0.08, 0.06, 0.04))
	if not state.get("on", true):
		draw_line(c + Vector2(-w, h * 1.6), c + Vector2(w, -h * 1.6), col, 2.0, true)
