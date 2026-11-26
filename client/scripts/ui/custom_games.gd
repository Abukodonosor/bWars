## Custom Games: the extra modes (every mode except Classic, mods' modes
## included) as cards with icon, name, two-line description and tags, and a
## details side panel with the full rules and a Play button. Play opens the
## match setup with that mode's options.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Rules = preload("res://sim/rules.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")

signal play_requested(mode_id: String)
signal back_requested

## Mode icon ids (data/modes "icon") -> icon library ids (feat/icons).
const ICONS := {"crossed_mandibles": "attack", "hive": "ant_hive", "flask": "build_page",
	"shield": "ant_major_shield_wall", "swords": "hero_queen_ant", "skull": "hero_matriarch_spider",
	"lightning": "attack_speed_up"}

var modes: Array[Dictionary] = []
var selected := ""
var _detail: RichTextLabel
var _play: Button
var _cards := {}


## Extra modes in card order (everything but the primary game).
static func extra_modes(all_modes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in all_modes:
		if str(m.get("id", "")) != MatchOptions.PRIMARY:
			out.append(m)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa := int(a.get("order", 1000))
		var ob := int(b.get("order", 1000))
		return oa < ob or (oa == ob and str(a["id"]) < str(b["id"])))
	return out


## Short tags for a card: "Raids high", "Waves", "No economy", ...
static func tags(mode: Dictionary) -> Array[String]:
	var r = Rules.from_mode(mode)
	var out: Array[String] = []
	if not r.economy_enabled:
		out.append("No economy")
	if r.waves_enabled:
		out.append("Waves")
	if r.raids_enabled():
		out.append("Raids " + r.pressure)
	if r.sandbox:
		out.append("Sandbox")
	if r.army_budget > 0:
		out.append("Army %d" % r.army_budget)
	if r.time_limit_minutes > 0:
		out.append("%d min" % int(r.time_limit_minutes))
	return out


static func icon_for(mode: Dictionary) -> Texture2D:
	var id := str(mode.get("icon", ""))
	return IconLibrary.icon(ICONS.get(id, id), "ui")


func setup(all_modes: Array) -> void:
	name = "CustomGames"
	modes = extra_modes(all_modes)
	var col := Style.screen(self, 1300.0)
	col.add_child(Style.title("Custom Games", 48))
	col.add_child(Style.text("Extra ways to play. The real game is PLAY (Classic Strategy).", true))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	col.add_child(body)
	var grid := GridContainer.new()
	grid.name = "Cards"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)
	for m in modes:
		var card := _card(m)
		grid.add_child(card)
		_cards[str(m["id"])] = card
	var side := Style.panel(body, 360.0)
	_detail = RichTextLabel.new()
	_detail.name = "Detail"
	_detail.bbcode_enabled = true
	_detail.custom_minimum_size = Vector2(340, 300)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_detail)
	_play = Style.button("Play", func() -> void: play_requested.emit(selected), true)
	_play.custom_minimum_size = Vector2(240, 56)
	side.add_child(_play)
	var buttons := Style.button_row(col)
	buttons.add_child(Style.button("Back", func() -> void: back_requested.emit()))
	if not modes.is_empty():
		_select(str(modes[0]["id"]))
		(_cards[selected] as Button).grab_focus.call_deferred()
	else:
		_detail.text = "No custom modes installed."
		_play.disabled = true


func _card(m: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Card_" + str(m["id"])
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(250, 150)
	b.tooltip_text = str(m.get("tooltip", ""))
	b.pressed.connect(func() -> void: _select(str(m["id"])))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.double_click:
			play_requested.emit(str(m["id"])))
	b.focus_entered.connect(func() -> void: _select(str(m["id"])))
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 8
	box.offset_top = 8
	box.offset_right = -8
	box.offset_bottom = -8
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	var icon := TextureRect.new()
	icon.texture = icon_for(m)
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(icon)
	var n := Style.text(str(m.get("name", m["id"])), false, 20)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(n)
	var d := Style.text(str(m.get("tooltip", m.get("description", ""))), true, 15)
	d.max_lines_visible = 2
	d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(d)
	var t := Style.text("  ".join(tags(m)), false, 14)
	t.add_theme_color_override("font_color", Style.GOLD)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(t)
	return b


func _select(id: String) -> void:
	selected = id
	for k: String in _cards:
		(_cards[k] as Button).set_pressed_no_signal(k == id)
	var m := MatchOptions.find_mode(modes, id)
	var r = Rules.from_mode(m)
	_detail.text = "[font_size=24][b]%s[/b][/font_size]\n\n%s\n\n[b]Win:[/b] %s\n\n[b]Rules[/b]\n• %s" % [
		str(m.get("name", id)), str(m.get("description", "")), "; or ".join(r.win_lines()), "\n• ".join(r.summary())]


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		back_requested.emit()
		get_viewport().set_input_as_handled()
