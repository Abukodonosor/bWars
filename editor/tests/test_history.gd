extends "res://sim/tests/test_case.gd"

const History = preload("res://editor/core/history.gd")

var value := 0


func _set_value(v: int) -> void:
	value = v


func test_undo_redo() -> void:
	var h := History.new()
	value = 1
	h.push("one", _set_value.bind(0), _set_value.bind(1))
	value = 2
	h.push("two", _set_value.bind(1), _set_value.bind(2))
	check_eq(h.undo_label(), "two", "label")
	h.undo()
	check_eq(value, 1, "undo")
	h.undo()
	check_eq(value, 0, "undo twice")
	check(not h.undo(), "nothing left")
	h.redo()
	check_eq(value, 1, "redo")
	value = 5
	h.push("five", _set_value.bind(1), _set_value.bind(5))
	check(not h.can_redo(), "new step clears redo")


func test_merge_key_coalesces() -> void:
	var h := History.new()
	for v in [1, 2, 3]:
		value = v
		h.push("type", _set_value.bind(0), _set_value.bind(v), "hp")
	check_eq(h.labels().size(), 1, "one step")
	h.undo()
	check_eq(value, 0, "undo to before the first keystroke")
	h.redo()
	check_eq(value, 3, "redo to the last keystroke")
	h.break_merge()
	h.push("type", _set_value.bind(3), _set_value.bind(4), "hp")
	check_eq(h.labels().size(), 2, "new step after break")


func test_dirty_tracking() -> void:
	var h := History.new()
	check(not h.is_dirty(), "clean")
	h.push("a", _set_value.bind(0), _set_value.bind(1))
	check(h.is_dirty(), "dirty")
	h.mark_saved()
	check(not h.is_dirty(), "saved")
	h.undo()
	check(h.is_dirty(), "undo past save")
	h.redo()
	check(not h.is_dirty(), "back at save point")
