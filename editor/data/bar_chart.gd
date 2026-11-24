## Horizontal bar chart comparing one metric across a faction's units, with the
## selected unit highlighted. One series, so no legend: the title names the
## metric. Thin bars, recessive grid, value labels only at bar ends, a hover
## tooltip per bar.
extends Control

const ETheme = preload("res://editor/ui/editor_theme.gd")

const ROW_H := 22.0
const LABEL_W := 112.0
const VALUE_W := 46.0

## [{"label": String, "value": float, "highlight": bool, "tip": String}]
var rows: Array = []
var value_format: Callable = func(v: float) -> String: return String.num(v, 1)
var _hover := -1


func set_rows(r: Array) -> void:
	rows = r
	custom_minimum_size.y = maxf(ROW_H * rows.size() + 6.0, 40.0)
	_hover = -1
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := 12
	var max_v := 0.0
	for r: Dictionary in rows:
		max_v = maxf(max_v, float(r["value"]))
	if max_v <= 0.0:
		max_v = 1.0
	var plot_w := size.x - LABEL_W - VALUE_W
	# Recessive guides at quarters.
	for q in range(1, 4):
		var gx := LABEL_W + plot_w * q / 4.0
		draw_line(Vector2(gx, 0), Vector2(gx, size.y), Color(1, 1, 1, 0.05), 1.0)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := i * ROW_H + 3.0
		var hl: bool = r.get("highlight", false)
		if i == _hover:
			draw_rect(Rect2(0, y - 1, size.x, ROW_H), Color(1, 1, 1, 0.04))
		var text_col := ETheme.TEXT if hl else ETheme.TEXT_DIM
		draw_string(font, Vector2(0, y + ROW_H * 0.66), str(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 8, fs, text_col)
		var w := maxf(plot_w * float(r["value"]) / max_v, 2.0)
		var bar := Rect2(LABEL_W, y + 5, w, ROW_H - 12)
		var col := ETheme.ACCENT if hl else Color("#59606b")
		draw_style_box(ETheme.box(col, 3, Color.TRANSPARENT, 0, 0, 0), bar)
		draw_string(font, Vector2(LABEL_W + w + 6, y + ROW_H * 0.66), value_format.call(float(r["value"])),
			HORIZONTAL_ALIGNMENT_LEFT, VALUE_W, fs, text_col)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := int((event.position.y - 3.0) / ROW_H)
		var h := i if i >= 0 and i < rows.size() else -1
		if h != _hover:
			_hover = h
			tooltip_text = str(rows[h].get("tip", "")) if h >= 0 else ""
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -1:
		_hover = -1
		queue_redraw()
