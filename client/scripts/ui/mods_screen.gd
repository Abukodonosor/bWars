## Mods screen (from the mode picker): every installed mod with an enable
## box and up/down to set the load order, the selected mod's description,
## version, author, requirements and overrides, the problems of the current
## set (conflicts, missing requirements) and its mod set hash. Saved to
## user://settings.cfg [mods] enabled; base always loads first.
##
## The start screen reloads its modes, maps and sides when this closes; a
## running match keeps the data it started with, hence the restart note.
## Static functions hold the logic (client/tests/test_mods_screen.gd).
extends Control

const Mods = preload("res://sim/mods.gd")
const Settings = preload("res://scripts/settings.gd")

signal closed(changed: bool)

const SECTION := "mods"
const RESTART_NOTE := "Mod changes apply to new matches. Restart Bug Wars if models or icons from a mod look stale."

var mods_dir := ""
var installed := {}
var enabled: Array[String] = []
var _start_enabled: Array[String] = []
var _list: VBoxContainer
var _info: RichTextLabel
var _status: RichTextLabel
var _focus := ""


# --- Logic ---

static func load_enabled(file: String = "") -> Array[String]:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	var out: Array[String] = []
	var v: Variant = cfg.get_value(SECTION, "enabled", [])
	if v is Array or v is PackedStringArray:
		for x: Variant in v:
			if str(x) != Mods.BASE_MOD and not out.has(str(x)):
				out.append(str(x))
	return out


## Rewrites only [mods]; every other section is kept.
static func save_enabled(list: Array[String], file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(SECTION, "enabled", list)
	return cfg.save(f)


## Enables (inserted by load_order among the enabled mods, after equals) or
## disables a mod.
static func toggle(list: Array[String], mods: Dictionary, id: String, on: bool) -> Array[String]:
	var out := list.duplicate()
	out.erase(id)
	if not on or id == Mods.BASE_MOD or not mods.has(id):
		return out
	var lo := int(mods[id]["load_order"])
	var at := out.size()
	for i in out.size():
		if mods.has(out[i]) and int(mods[out[i]]["load_order"]) > lo:
			at = i
			break
	out.insert(at, id)
	return out


## Moves an enabled mod `delta` places in the load order (clamped).
static func move(list: Array[String], id: String, delta: int) -> Array[String]:
	var out := list.duplicate()
	var i := out.find(id)
	if i < 0:
		return out
	var j := clampi(i + delta, 0, out.size() - 1)
	out.remove_at(i)
	out.insert(j, id)
	return out


## Row order: base, the enabled mods in load order, then the rest by
## (load_order, id).
static func rows(mods: Dictionary, list: Array[String]) -> Array[String]:
	var out: Array[String] = []
	if mods.has(Mods.BASE_MOD):
		out.append(Mods.BASE_MOD)
	for id in list:
		if mods.has(id):
			out.append(id)
	var rest: Array = mods.keys().filter(func(id: String) -> bool: return not out.has(id))
	rest.sort_custom(func(a: String, b: String) -> bool:
		var la := int(mods[a]["load_order"])
		var lb := int(mods[b]["load_order"])
		return la < lb or (la == lb and a < b))
	for id: String in rest:
		out.append(id)
	return out


## {order, hash, errors, notes} of a would-be mod set (shown live).
static func check_set(mods_dir_path: String, list: Array[String]) -> Dictionary:
	var errors: Array = []
	var mods := Mods.discover(mods_dir_path, errors)
	var order := Mods.load_order(list, mods, errors)
	var merged := Mods.merge(order, mods)
	errors.append_array(merged["errors"])
	return {"order": order, "hash": Mods.set_hash(order, mods), "errors": errors, "notes": merged["notes"]}


# --- UI ---

func setup(dir: String = "") -> void:
	mods_dir = dir if not dir.is_empty() else Mods.default_mods_dir()
	var errors: Array = []
	installed = Mods.discover(mods_dir, errors)
	enabled.assign(load_enabled().filter(func(id: String) -> bool: return installed.has(id)))
	_start_enabled = enabled.duplicate()
	_build()
	_refresh()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.035, 0.02, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)
	var title := Label.new()
	title.text = "Mods"
	title.add_theme_font_size_override("font_size", 32)
	col.add_child(title)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	col.add_child(body)
	var left := PanelContainer.new()
	left.theme_type_variation = &"HudFrame"
	left.custom_minimum_size = Vector2(520, 0)
	body.add_child(left)
	var scroll := ScrollContainer.new()
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "ModList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_info = RichTextLabel.new()
	_info.name = "ModInfo"
	_info.bbcode_enabled = true
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_info)
	_status = RichTextLabel.new()
	_status.name = "SetStatus"
	_status.bbcode_enabled = true
	_status.fit_content = true
	right.add_child(_status)
	var note := Label.new()
	note.text = RESTART_NOTE
	note.theme_type_variation = &"MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	col.add_child(buttons)
	var done := Button.new()
	done.focus_mode = Control.FOCUS_NONE
	done.name = "Done"
	done.text = "  Save and close  "
	done.custom_minimum_size = Vector2(200, 46)
	done.pressed.connect(_close.bind(true))
	buttons.add_child(done)
	var cancel := Button.new()
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.name = "Cancel"
	cancel.text = "  Cancel  "
	cancel.custom_minimum_size = Vector2(140, 46)
	cancel.pressed.connect(_close.bind(false))
	buttons.add_child(cancel)


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
		_list.remove_child(c)
	for id in rows(installed, enabled):
		var m: Dictionary = installed[id]
		var row := HBoxContainer.new()
		row.name = "Row_" + id
		_list.add_child(row)
		var cb := CheckBox.new()
		cb.name = "Enabled"
		cb.button_pressed = id == Mods.BASE_MOD or enabled.has(id)
		cb.disabled = id == Mods.BASE_MOD
		cb.tooltip_text = "The base game always loads first" if id == Mods.BASE_MOD else "Enable this mod"
		cb.toggled.connect(func(on: bool) -> void:
			enabled = toggle(enabled, installed, id, on)
			_focus = id
			_refresh())
		row.add_child(cb)
		var name_button := Button.new()
		name_button.focus_mode = Control.FOCUS_NONE
		name_button.flat = true
		name_button.text = "%s  %s" % [m["name"], m["version"]]
		name_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_button.pressed.connect(func() -> void:
			_focus = id
			_show_info())
		row.add_child(name_button)
		for pair in [["▲", -1], ["▼", 1]]:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.text = pair[0]
			b.disabled = not enabled.has(id)
			b.tooltip_text = "Load earlier" if pair[1] < 0 else "Load later (later mods win conflicts)"
			b.pressed.connect(func() -> void:
				enabled = move(enabled, id, pair[1])
				_focus = id
				_refresh())
			row.add_child(b)
	var status := check_set(mods_dir, enabled)
	var lines := "[b]Load order:[/b] %s\n[b]Mod set hash:[/b] %s" % [" > ".join(status["order"]), status["hash"]]
	for e: String in status["errors"]:
		lines += "\n[color=#ff6a50]%s[/color]" % e
	for n: String in status["notes"]:
		lines += "\n[color=#e8c060]%s[/color]" % n
	_status.text = lines
	_show_info()


func _show_info() -> void:
	var id := _focus if installed.has(_focus) else Mods.BASE_MOD
	if not installed.has(id):
		_info.text = "No mods found in %s" % mods_dir
		return
	var m: Dictionary = installed[id]
	var req: Array = m["requires"]
	var ov: Array = m["overrides"]
	_info.text = "[font_size=22][b]%s[/b][/font_size]  %s by %s\n\n%s\n\n[b]Requires:[/b] %s\n[b]Changes:[/b] %s" % [
		m["name"], m["version"], m["author"], m["description"],
		", ".join(req) if not req.is_empty() else "nothing", ", ".join(ov) if not ov.is_empty() else "nothing (adds only)"]


func _close(save: bool) -> void:
	var changed := save and enabled != _start_enabled
	if save:
		var err := save_enabled(enabled)
		if err != OK:
			push_warning("could not save the mod list (error %d)" % err)
	closed.emit(changed)
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close(false)
		get_viewport().set_input_as_handled()
