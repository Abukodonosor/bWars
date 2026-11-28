## The one place Tab is handled (SC2 subgroups): Tab moves the active
## subgroup forward, Shift+Tab back. It runs in _input, before any GUI, so no
## widget, open evolve panel or tooltip can eat it, and Godot's focus
## traversal (ui_focus_next) never sees the key. Text fields keep their Tab.
## A short message says which group Tab moved to.
extends Node

const Selection = preload("res://scripts/selection.gd")
const ChurnOverlay = preload("ui_churn_overlay.gd")

var selection: Selection
## hud.gd (show_message) and the world's data for names.
var hud: Node


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.physical_keycode != KEY_TAB or k.ctrl_pressed or k.alt_pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	get_viewport().set_input_as_handled()
	if focus != null:
		focus.release_focus()
	if selection == null or k.echo:
		return
	var types := selection.subgroup_types()
	if types.size() < 2:
		return
	selection.cycle_subgroup(k.shift_pressed)
	var t := selection.active_type()
	var label := "%s  x%d   (%d / %d)" % [_name(t), selection.active_ids().size(),
		selection.active_subgroup % types.size() + 1, types.size()]
	ChurnOverlay.notes["tab"] = label
	if hud != null and hud.has_method("show_message"):
		hud.show_message("Group: " + label, 1.2)


func _name(type_id: String) -> String:
	var data = selection.world.data
	if data.units.has(type_id):
		return data.units[type_id].name
	if data.buildings.has(type_id):
		return data.buildings[type_id].name
	return type_id
