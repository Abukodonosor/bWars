## The lobby's two overlays: Select Map (the menu's MapPicker, filtered to
## maps with enough start locations for the slots in use unless "Show all")
## and Quick Match (mode, player count for FFA, bot difficulty -> a
## generated lobby to review before Start). Each overlay is a dimmed
## full-rect Control; Esc or Cancel closes it.
extends RefCounted

const Style = preload("res://scripts/ui/menu_style.gd")
const MapPicker = preload("res://scripts/ui/map_picker.gd")
const SlotOps = preload("res://scripts/ui/lobby/slot_ops.gd")

const DIFFS := [["easy", "Easy"], ["medium", "Normal"], ["hard", "Hard"], ["brutal", "Brutal"]]


static func _overlay(owner: Control, title: String, width: float) -> Array:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(c)
	var holder := VBoxContainer.new()
	c.add_child(holder)
	var box := Style.panel(holder, width)
	box.add_child(Style.heading(title))
	owner.add_child(o)
	return [o, box]


## `on_pick(entry)` gets the chosen map entry.
static func select_map(owner: Control, maps: Array, in_use: int, current_id: String, on_pick: Callable) -> Control:
	var ob := _overlay(owner, "Select Map", 640.0)
	var o: Control = ob[0]
	var box: VBoxContainer = ob[1]
	var picker := MapPicker.new()
	box.add_child(picker)
	var fit := func(all: bool) -> Array:
		return maps if all else maps.filter(func(m: Dictionary) -> bool: return int(m.get("players", 2)) >= in_use)
	picker.set_maps(fit.call(false), current_id)
	var show_all := CheckBox.new()
	show_all.text = "Show maps with fewer than %d start locations" % in_use
	show_all.toggled.connect(func(on: bool) -> void: picker.set_maps(fit.call(on), current_id))
	box.add_child(show_all)
	var row := Style.button_row(box)
	row.add_child(Style.button("Cancel", o.queue_free))
	row.add_child(Style.button("OK", func() -> void:
		if not picker.selected().is_empty():
			on_pick.call(picker.selected())
		o.queue_free(), true))
	picker.list.grab_focus.call_deferred()
	return o


## `on_done(result)` gets SlotOps.quick_match()'s {map, slots}.
static func quick_match(owner: Control, maps: Array, seed_value: int, on_done: Callable) -> Control:
	var ob := _overlay(owner, "Quick Match", 460.0)
	var o: Control = ob[0]
	var box: VBoxContainer = ob[1]
	var g := Style.grid(2)
	box.add_child(g)
	var mode := Style.options(SlotOps.MODES)
	Style.row(g, "Mode", mode, "Teams are balanced: you plus bots, even sides")
	var count := SpinBox.new()
	count.min_value = 3
	count.max_value = 8
	count.value = 4
	Style.row(g, "Players (FFA)", count, "Free-for-all size, 3 to 8")
	var diff := Style.options(DIFFS.map(func(d: Array) -> String: return d[0]), DIFFS.map(func(d: Array) -> String: return d[1]))
	diff.select(1)
	Style.row(g, "Bot difficulty", diff, "")
	var err := Style.text("", false, 14)
	err.add_theme_color_override("font_color", Color("ff8a6a"))
	box.add_child(err)
	var row := Style.button_row(box)
	row.add_child(Style.button("Cancel", o.queue_free))
	row.add_child(Style.button("Generate", func() -> void:
		var r := SlotOps.quick_match(maps, SlotOps.MODES[mode.selected], int(count.value),
			str(DIFFS[diff.selected][0]), seed_value)
		if r.has("error"):
			err.text = str(r["error"])
			return
		on_done.call(r)
		o.queue_free(), true))
	mode.grab_focus.call_deferred()
	return o
