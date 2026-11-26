## F10 performance overlay: FPS, frame time, sim time, draw calls, units.
## Lets the player judge performance on their own hardware. Owned by the
## Graphics node (graphics_quality.gd); the text comes from format() so the
## layout is testable headless.
extends CanvasLayer

const Stats := preload("res://scripts/perf_stats.gd")

var quality_label := ""
var _label: Label
var _frame_ms := 16.7
var _refresh := 0.0


func _ready() -> void:
	layer = 100
	_label = Label.new()
	_label.position = Vector2(12, 56)
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _process(delta: float) -> void:
	Stats.end_frame()
	_frame_ms = lerpf(_frame_ms, delta * 1000.0, 0.1)
	_refresh -= delta
	if not visible or _refresh > 0.0:
		return
	_refresh = 0.25
	_label.text = format({
		"fps": Performance.get_monitor(Performance.TIME_FPS), "frame_ms": _frame_ms, "sim_ms": Stats.sim_ms,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"units": Stats.units, "animated": Stats.animated, "statues": Stats.statues, "quality": quality_label,
	})


static func format(s: Dictionary) -> String:
	return "%d FPS  %.1f ms frame  %.1f ms sim\n%d draw calls  %dk tris\n%d units (%d animated, %d far)\nquality %s   [F10]" % [
		int(s.get("fps", 0)), float(s.get("frame_ms", 0.0)), float(s.get("sim_ms", 0.0)),
		int(s.get("draw_calls", 0)), int(s.get("primitives", 0)) / 1000,
		int(s.get("units", 0)), int(s.get("animated", 0)), int(s.get("statues", 0)), str(s.get("quality", "")),
	]
