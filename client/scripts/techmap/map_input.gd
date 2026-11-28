## Mouse and keys of a techmap_view.gd: wheel zoom at the pointer, middle
## drag pan, click on empty map clears the path; arrows pan, Home fits,
## + / - zoom, L folds the legend, Ctrl+F searches, Esc closes (menu only;
## in a match game.gd owns Esc). Keys act only while the map is open.
extends Node

const PAN_STEP := 80.0
const PAN_KEYS := {KEY_LEFT: Vector2(1, 0), KEY_RIGHT: Vector2(-1, 0), KEY_UP: Vector2(0, 1), KEY_DOWN: Vector2(0, -1)}

var view: Control
var _dragging := false


func body_input(e: InputEvent) -> void:
	var pz: Node = view._pz
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			pz.zoom_at(1.15, mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			pz.zoom_at(1.0 / 1.15, mb.position)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not view.focus.is_empty():
			view.select(view.focus)
		view._body.accept_event()
	elif e is InputEventMouseMotion and _dragging:
		pz.pan_by((e as InputEventMouseMotion).relative)
		view._body.accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if not view.visible or not (e is InputEventKey) or not e.pressed:
		return
	var k := e as InputEventKey
	var pz: Node = view._pz
	var mid: Vector2 = view._body.size / 2.0
	match k.keycode:
		KEY_ESCAPE:
			if not view.standalone:
				return
			view.close_panel()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			pz.pan_by(PAN_KEYS[k.keycode] * PAN_STEP, true)
		KEY_HOME:
			view.fit()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			pz.zoom_at(1.2, mid)
		KEY_MINUS, KEY_KP_SUBTRACT:
			pz.zoom_at(1.0 / 1.2, mid)
		KEY_L:
			view._legend.toggle()
		KEY_F:
			if not k.ctrl_pressed:
				return
			view._search.grab_focus()
		_:
			return
	get_viewport().set_input_as_handled()
