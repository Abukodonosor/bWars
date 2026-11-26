## Mode picker: the first start-screen step, before map and side. Big cards
## (icon, name, description, key rules, win condition), a Customize panel
## whose advanced toggles override the mode's rules (with "Reset to mode
## default"), and a footer for Mods, sandbox/demo entries and Quit.
##
## The default pick is Combat Sim; the last pick and its customization are
## remembered in user://settings.cfg [modes]. The static functions are the
## logic (mode list, customization, flags) and are tested headless
## (client/tests/test_mode_select.gd); the rest only builds Controls.
extends Control

const Rules = preload("res://sim/rules.gd")
const Settings = preload("res://scripts/settings.gd")

signal chosen(mode_id: String, overrides: Dictionary)
signal mods_requested

const DEFAULT_MODE := "combat_sim"
const SECTION := "modes"

## Customize panel rows: [label, rules path, kind, options]. kind: "enum"
## (options = values), "bool", "int" (options = [min, max, step]).
const CUSTOM_FIELDS := [
	["Fog of war", "fog", "enum", ["normal", "explored", "off"]],
	["Day and night", "day_night/enabled", "bool", []],
	["Raid pressure", "raids/pressure", "enum", ["off", "low", "normal", "high", "brutal"]],
	["Neutral creeps (%)", "neutrals/density_percent", "int", [0, 200, 25]],
	["Starting workers", "economy/start_workers", "int", [0, 30, 1]],
	["Gather rate (%)", "economy/gather_rate_percent", "int", [25, 400, 25]],
	["Starting army (points)", "army/budget", "int", [0, 5000, 100]],
	["Supply cap", "supply_cap", "int", [20, 400, 10]],
	["Start with a hero", "heroes/start_with_hero", "bool", []],
	["Hero max level", "heroes/max_level", "int", [1, 10, 1]],
	["Evolution needs combat XP", "evolution/xp_gating", "bool", []],
	["Super forms", "evolution/super_forms", "bool", []],
	["Elements", "evolution/elements", "bool", []],
	["Loot drops", "loot", "bool", []],
	["Game speed", "game_speed", "enum", ["slow", "normal", "fast", "faster"]],
	["Time limit (minutes, 0 = none)", "time_limit_minutes", "int", [0, 120, 5]],
	["AI difficulty", "ai/difficulty", "enum", ["easy", "normal", "hard", "brutal"]],
]
## Card glyph colours per icon id (anything else gets the first).
const ICON_COLORS := {"crossed_mandibles": Color("e8553a"), "hive": Color("e0b040"), "flask": Color("6ac0e0"),
	"shield": Color("70c060"), "swords": Color("d070d0"), "skull": Color("c0c0c0"), "lightning": Color("f0e060")}

var modes: Array[Dictionary] = []
var selected := ""
## Mode id -> partial rules block (only what the player changed).
var overrides := {}

var _cards := {}
var _detail: RichTextLabel
var _custom_panel: Control
var _custom_controls := {}
var _footer: HBoxContainer
var _syncing := false


# --- Logic (static, tested headless) ---

## Modes for the picker in card order, and the one to select: `last` if it
## still exists, else Combat Sim, else the first.
static func mode_list(all_modes: Array, last: String) -> Dictionary:
	var list: Array[Dictionary] = []
	for m: Variant in all_modes:
		if m is Dictionary and m.has("id"):
			list.append(m)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa := int(a.get("order", 1000))
		var ob := int(b.get("order", 1000))
		return oa < ob or (oa == ob and str(a["id"]) < str(b["id"])))
	var ids := list.map(func(m: Dictionary) -> String: return str(m["id"]))
	var pick: String = last if ids.has(last) else (DEFAULT_MODE if ids.has(DEFAULT_MODE) else (ids[0] if not ids.is_empty() else ""))
	return {"list": list, "selected": pick}


static func find_mode(all_modes: Array, id: String) -> Dictionary:
	for m: Dictionary in all_modes:
		if str(m.get("id", "")) == id:
			return m
	return {}


## Value at a "a/b" rules path ({} rules block -> Rules.DEFAULTS fallback).
static func value_at(block: Dictionary, path: String) -> Variant:
	var node: Variant = block
	for key in path.split("/"):
		if not node is Dictionary or not (node as Dictionary).has(key):
			return null
		node = node[key]
	return node


## A partial rules block setting one path, e.g. {"raids": {"pressure": "low"}}.
static func patch_for(path: String, value: Variant) -> Dictionary:
	var keys := path.split("/")
	var out: Dictionary = {keys[keys.size() - 1]: value}
	for i in range(keys.size() - 2, -1, -1):
		out = {keys[i]: out}
	return out


## The customization after setting `path` to `value`: only fields that differ
## from the mode stay (setting a field back to the mode's value drops it).
static func customize(mode: Dictionary, current: Dictionary, path: String, value: Variant) -> Dictionary:
	var base = Rules.from_mode(mode)
	var now = Rules.from_mode(mode, current)
	now.apply_overrides(patch_for(path, value))
	return now.diff_from(base)


## Effective value of a Customize field for the mode plus customization.
static func field_value(mode: Dictionary, current: Dictionary, path: String) -> Variant:
	return value_at(Rules.from_mode(mode, current).to_dict(), path)


## Card text: {title, description, rules (key rule lines), win, tooltip}.
static func card_text(mode: Dictionary, current: Dictionary = {}) -> Dictionary:
	var r = Rules.from_mode(mode, current)
	return {"title": str(mode.get("name", mode.get("id", ""))), "description": str(mode.get("description", "")),
		"rules": r.summary(), "win": r.win_lines(), "tooltip": str(mode.get("tooltip", "")),
		"customized": not current.is_empty()}


## Launch flags for the picked mode: --mode, --rules (customization as
## JSON) and the mode's game speed.
static func match_flags(mode: Dictionary, current: Dictionary) -> PackedStringArray:
	var out := PackedStringArray(["--mode=%s" % str(mode.get("id", ""))])
	if not current.is_empty():
		out.append("--rules=%s" % JSON.stringify(current, "", true))
	out.append("--speed=%s" % Rules.from_mode(mode, current).game_speed)
	return out


## Sides ({label, value, info, faction}) the mode allows.
static func filter_sides(sides: Array, rules) -> Array:
	return sides.filter(func(s: Dictionary) -> bool:
		return rules.side_allowed(str(s["value"]), str(s.get("faction", s["value"])), s.get("species", false)))


## Maps ({label, path, players, id, ...}) the mode allows.
static func filter_maps(maps: Array, rules) -> Array:
	return maps.filter(func(m: Dictionary) -> bool:
		return rules.map_allowed({"id": m.get("id", ""), "players": m.get("players", 2)}))


static func load_choice(file: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	var o: Variant = cfg.get_value(SECTION, "overrides", {})
	return {"last": str(cfg.get_value(SECTION, "last", DEFAULT_MODE)), "overrides": o if o is Dictionary else {}}


## Rewrites only [modes]; every other section is kept.
static func save_choice(last: String, all_overrides: Dictionary, file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(SECTION, "last", last)
	cfg.set_value(SECTION, "overrides", all_overrides)
	return cfg.save(f)


# --- UI ---

func setup(all_modes: Array) -> void:
	var saved := load_choice()
	var picked := mode_list(all_modes, str(saved["last"]))
	modes = picked["list"]
	selected = picked["selected"]
	overrides = saved["overrides"]
	_build()
	_select(selected)


func current_mode() -> Dictionary:
	return find_mode(modes, selected)


func current_overrides() -> Dictionary:
	return overrides.get(selected, {})


## Adds a footer button (Mods, Demo, Map editor, Quit; feat/demo-sandbox can
## put Demo / Sandbox and Watch demo here).
func add_footer_button(text: String, on_press: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.name = text.replace(" ", "").replace("/", "")
	b.text = "  %s  " % text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(130, 44)
	b.pressed.connect(on_press)
	_footer.add_child(b)
	return b


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)
	var title := Label.new()
	title.text = "BUG WARS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color("ffcf5a"))
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	col.add_child(title)
	var heading := Label.new()
	heading.text = "Choose a game mode"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 22)
	col.add_child(heading)

	var cards := HFlowContainer.new()
	cards.name = "Cards"
	cards.alignment = FlowContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("h_separation", 12)
	cards.add_theme_constant_override("v_separation", 12)
	col.add_child(cards)
	for m in modes:
		var card := _card(m)
		cards.add_child(card)
		_cards[str(m["id"])] = card

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	col.add_child(body)
	var detail_panel := PanelContainer.new()
	detail_panel.theme_type_variation = &"HudFrame"
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(detail_panel)
	_detail = RichTextLabel.new()
	_detail.name = "Detail"
	_detail.bbcode_enabled = true
	_detail.fit_content = false
	_detail.custom_minimum_size = Vector2(420, 200)
	detail_panel.add_child(_detail)
	_custom_panel = _build_customize()
	_custom_panel.visible = false
	body.add_child(_custom_panel)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	col.add_child(buttons)
	var next := Button.new()
	next.focus_mode = Control.FOCUS_NONE
	next.name = "Next"
	next.text = "  Next: map and side  "
	next.custom_minimum_size = Vector2(240, 50)
	next.pressed.connect(func() -> void: _confirm())
	buttons.add_child(next)
	var custom := Button.new()
	custom.focus_mode = Control.FOCUS_NONE
	custom.name = "Customize"
	custom.text = "  Customize rules  "
	custom.toggle_mode = true
	custom.custom_minimum_size = Vector2(180, 50)
	custom.toggled.connect(func(on: bool) -> void: _custom_panel.visible = on)
	buttons.add_child(custom)
	_footer = HBoxContainer.new()
	_footer.name = "Footer"
	_footer.alignment = BoxContainer.ALIGNMENT_CENTER
	_footer.add_theme_constant_override("separation", 12)
	col.add_child(_footer)
	add_footer_button("Mods", func() -> void: mods_requested.emit(), "Enable, disable and order mods")
	next.grab_focus.call_deferred()


func _card(m: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Card_" + str(m["id"])
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(230, 150)
	b.tooltip_text = str(m.get("tooltip", ""))
	b.pressed.connect(func() -> void: _select(str(m["id"])))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.double_click:
			_select(str(m["id"]))
			_confirm())
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 10
	box.offset_right = -10
	box.offset_top = 8
	box.offset_bottom = -8
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var icon := ModeIcon.new()
	icon.icon_id = str(m.get("icon", ""))
	icon.custom_minimum_size = Vector2(0, 52)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	var name_label := Label.new()
	name_label.text = str(m.get("name", m["id"]))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)
	var tip := Label.new()
	tip.text = str(m.get("tooltip", ""))
	tip.theme_type_variation = &"MutedLabel"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tip)
	return b


func _build_customize() -> Control:
	var panel := PanelContainer.new()
	panel.name = "CustomizePanel"
	panel.theme_type_variation = &"HudFrame"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(430, 220)
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	col.add_child(grid)
	for f: Array in CUSTOM_FIELDS:
		var l := Label.new()
		l.text = f[0]
		grid.add_child(l)
		var path: String = f[1]
		var c: Control
		match f[2]:
			"enum":
				var o := OptionButton.new()
				for v: String in f[3]:
					o.add_item(v.capitalize())
				o.item_selected.connect(func(i: int) -> void: _set_field(path, f[3][i]))
				c = o
			"bool":
				var cb := CheckBox.new()
				cb.toggled.connect(func(on: bool) -> void: _set_field(path, on))
				c = cb
			"int":
				var s := SpinBox.new()
				s.min_value = f[3][0]
				s.max_value = f[3][1]
				s.step = f[3][2]
				s.value_changed.connect(func(v: float) -> void: _set_field(path, int(v)))
				c = s
		c.name = path.replace("/", "_")
		grid.add_child(c)
		_custom_controls[path] = c
	var reset := Button.new()
	reset.focus_mode = Control.FOCUS_NONE
	reset.name = "ResetRules"
	reset.text = "Reset to mode default"
	reset.pressed.connect(func() -> void:
		overrides.erase(selected)
		_refresh())
	col.add_child(reset)
	return panel


func _select(id: String) -> void:
	selected = id
	for k: String in _cards:
		(_cards[k] as Button).set_pressed_no_signal(k == id)
	_refresh()


func _set_field(path: String, value: Variant) -> void:
	if _syncing:
		return
	var patch := customize(current_mode(), current_overrides(), path, value)
	if patch.is_empty():
		overrides.erase(selected)
	else:
		overrides[selected] = patch
	_refresh()


func _refresh() -> void:
	var m := current_mode()
	if m.is_empty():
		_detail.text = "No modes found (data/modes)."
		return
	var t := card_text(m, current_overrides())
	var text := "[font_size=24][b]%s[/b][/font_size]%s\n%s\n\n[b]Win:[/b] %s\n\n[b]Rules[/b]\n• %s" % [
		t["title"], "  [color=#e8b040](customized)[/color]" if t["customized"] else "", t["description"],
		"; or ".join(t["win"]), "\n• ".join(t["rules"])]
	_detail.text = text
	_syncing = true
	for path: String in _custom_controls:
		var v: Variant = field_value(m, current_overrides(), path)
		var c: Control = _custom_controls[path]
		if c is OptionButton:
			var f: Array = CUSTOM_FIELDS.filter(func(x: Array) -> bool: return x[1] == path)[0]
			(c as OptionButton).select(maxi(0, (f[3] as Array).find(str(v))))
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(v)
		elif c is SpinBox:
			(c as SpinBox).value = float(v) if v != null else 0.0
	_syncing = false


func _confirm() -> void:
	if selected.is_empty():
		return
	var err := save_choice(selected, overrides)
	if err != OK:
		push_warning("could not save the mode choice (error %d)" % err)
	chosen.emit(selected, current_overrides())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		_confirm()
		get_viewport().set_input_as_handled()


## A chitin hexagon with a simple glyph per mode icon id.
class ModeIcon extends Control:
	var icon_id := ""

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		var col: Color = ICON_COLORS.get(icon_id, ICON_COLORS["crossed_mandibles"])
		var hex := PackedVector2Array()
		for i in 6:
			hex.append(c + Vector2.from_angle(PI / 6.0 + i * PI / 3.0) * r)
		draw_colored_polygon(hex, col.darkened(0.6))
		hex.append(hex[0])
		draw_polyline(hex, col, 2.0)
		var g := r * 0.55
		match icon_id:
			"crossed_mandibles", "swords":
				draw_line(c + Vector2(-g, -g), c + Vector2(g, g), col, 3.0)
				draw_line(c + Vector2(g, -g), c + Vector2(-g, g), col, 3.0)
			"hive":
				draw_rect(Rect2(c - Vector2(g, g) * 0.7, Vector2(g, g) * 1.4), col, false, 2.0)
			"flask":
				draw_circle(c + Vector2(0, g * 0.3), g * 0.6, col)
				draw_line(c + Vector2(0, -g), c + Vector2(0, -g * 0.2), col, 3.0)
			"shield":
				draw_arc(c, g, 0.0, PI, 16, col, 3.0)
				draw_line(c + Vector2(-g, 0), c + Vector2(g, 0), col, 3.0)
			"skull":
				draw_circle(c, g * 0.8, col)
				draw_circle(c + Vector2(-g * 0.3, -g * 0.1), g * 0.18, col.darkened(0.7))
				draw_circle(c + Vector2(g * 0.3, -g * 0.1), g * 0.18, col.darkened(0.7))
			"lightning":
				draw_polyline(PackedVector2Array([c + Vector2(g * 0.3, -g), c + Vector2(-g * 0.3, 0),
					c + Vector2(g * 0.3, 0), c + Vector2(-g * 0.3, g)]), col, 3.0)
			_:
				draw_circle(c, g * 0.5, col)
