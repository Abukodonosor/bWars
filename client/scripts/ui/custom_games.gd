## Custom Games: the extra modes (every mode except Classic, mods' modes
## included) as cards (custom_game_card.gd: icon, name, two lines, tags,
## Play) and a details side panel with the full rules. Play opens the
## match setup with that mode's options. Cards scroll only when mods add
## more than fit.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Rules = preload("res://sim/rules.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")
const Card = preload("res://scripts/ui/custom_game_card.gd")

signal play_requested(mode_id: String)
signal back_requested

## Mode icon ids (data/modes "icon") -> icon library ids.
const ICONS := {"crossed_mandibles": "attack", "hive": "ant_hive", "flask": "build_page",
	"shield": "ant_major_shield_wall", "swords": "hero_queen_ant", "skull": "hero_matriarch_spider",
	"lightning": "attack_speed_up"}
const COLUMNS := 2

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
	var col := Style.screen(self, 1180.0)
	col.add_child(Style.title("Custom Games", 48))
	var sub := Style.text("Other ways to play. The standard game is PLAY on the main menu.", true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	col.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * 330 + 12, mini(3, ceili(modes.size() / float(COLUMNS))) * 150 + 12)
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Cards"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for m in modes:
		var card := Card.new()
		card.setup(m, icon_for(m), tags(m))
		card.picked.connect(_select)
		card.play.connect(func(id: String) -> void: play_requested.emit(id))
		grid.add_child(card)
		_cards[str(m["id"])] = card
	var side := Style.panel(body, 400.0)
	_detail = RichTextLabel.new()
	_detail.name = "Detail"
	_detail.bbcode_enabled = true
	_detail.custom_minimum_size = Vector2(370, 330)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_detail)
	_play = Style.button("Play", func() -> void: play_requested.emit(selected), true)
	_play.name = "PlaySelected"
	side.add_child(_play)
	var bar := HBoxContainer.new()
	bar.add_child(Style.button("Back", func() -> void: back_requested.emit()))
	col.add_child(bar)
	if not modes.is_empty():
		_select(str(modes[0]["id"]))
		(_cards[selected] as Control).grab_focus.call_deferred()
	else:
		_detail.text = "No custom modes installed."
		_play.disabled = true


func _select(id: String) -> void:
	selected = id
	for k: String in _cards:
		(_cards[k] as Card).set_selected(k == id)
	var m := MatchOptions.find_mode(modes, id)
	var r = Rules.from_mode(m)
	_detail.text = "[font_size=26][color=#ffcf5a][b]%s[/b][/color][/font_size]\n\n%s\n\n[b]Win:[/b] %s\n\n[b]Rules[/b]\n• %s" % [
		str(m.get("name", id)), str(m.get("description", "")), "; or ".join(r.win_lines()), "\n• ".join(r.summary())]


func _unhandled_input(event: InputEvent) -> void:
	if visible and Style.is_back(event):
		back_requested.emit()
		get_viewport().set_input_as_handled()
