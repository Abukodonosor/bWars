## Right lobby panel: a compact "Game Options" box (speed, fog, heroes,
## day/night, raids) bound to the menu's MatchOptionsPanel, whose overlay
## ("More options...") keeps the full list, and the lobby log below it.
extends VBoxContainer

const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

## [option id, label, values (enum) or [] for on/off, value labels].
const SHOWN := [["speed", "Speed", ["", "slow", "normal", "fast", "faster"], ["Default", "Slow", "Normal", "Fast", "Faster"]],
	["fog", "Fog", ["normal", "off"], ["Standard", "Always visible"]],
	["heroes", "Heroes", [], []], ["day_night", "Day/Night", [], []],
	["raids", "Raids", ["off", "low", "normal", "high"], []]]
const LOG_LINES := 40

var options: Control
var log_box: RichTextLabel
var _picks := {}


func setup(options_panel: Control) -> void:
	options = options_panel
	add_theme_constant_override("separation", 6)
	add_child(Style.heading("Game Options"))
	var g := GridContainer.new()
	g.columns = 2
	add_child(g)
	for o: Array in SHOWN:
		var l := Style.text(o[1], true, 14)
		g.add_child(l)
		var p := OptionButton.new()
		p.custom_minimum_size.x = 130
		p.add_theme_font_size_override("font_size", 14)
		var vals: Array = o[2] if not (o[2] as Array).is_empty() else [true, false]
		for k in vals.size():
			var lab: String = o[3][k] if k < (o[3] as Array).size() else (
				("On" if vals[k] else "Off") if vals[k] is bool else MatchOptions.label_of(str(vals[k])))
			p.add_item(lab)
		var id: String = o[0]
		p.item_selected.connect(func(k: int) -> void: options.set_value(id, vals[k]))
		g.add_child(p)
		_picks[id] = [p, vals]
	var more := Style.button("More options...", func() -> void: options.open(), false,
		"Creeps, loot, starting resources, win condition, hero level")
	more.add_theme_font_size_override("font_size", 14)
	add_child(more)
	add_child(Style.heading("Lobby"))
	log_box = RichTextLabel.new()
	log_box.custom_minimum_size = Vector2(220, 150)
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 13)
	add_child(log_box)
	options.changed.connect(sync)
	sync()


## Pulls the current values from the options panel into the dropdowns.
func sync() -> void:
	for id: String in _picks:
		var p: OptionButton = _picks[id][0]
		var k: int = (_picks[id][1] as Array).find(options.values.get(id))
		p.select(k if k >= 0 else 0)


func log_line(t: String) -> void:
	if log_box.get_paragraph_count() > LOG_LINES:
		log_box.remove_paragraph(0)
	log_box.append_text(t + "\n")
