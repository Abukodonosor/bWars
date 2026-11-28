## Game options next to the info plate: Speed always shown; "More" unfolds
## fog, heroes, day/night and raids; "All options..." opens the menu's full
## MatchOptionsPanel overlay, which owns the values.
extends VBoxContainer

const MatchOptions = preload("res://scripts/ui/match_options.gd")
const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")

## [option id, label, values ([] = on/off), value labels].
const SHOWN := [["speed", "Speed", ["", "slow", "normal", "fast", "faster"], ["Default", "Slow", "Normal", "Fast", "Faster"]],
	["fog", "Fog", ["normal", "explored", "off"], ["Standard", "Explored", "Always visible"]],
	["heroes", "Heroes", [], []], ["day_night", "Day/Night", [], []],
	["raids", "Raids", ["off", "low", "normal", "high"], ["Off", "Low", "Normal", "High"]]]

var options: Control
var _picks := {}
var _more: Array[Control] = []
var _toggle: Button


func setup(options_panel: Control) -> void:
	options = options_panel
	custom_minimum_size.x = 300
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	add_child(head)
	head.add_child(LT.caps("Game options"))
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(pad)
	_toggle = Button.new()
	_toggle.text = "More"
	_toggle.tooltip_text = "Fog, heroes, day/night, raids"
	_toggle.toggle_mode = true
	_toggle.toggled.connect(_fold)
	head.add_child(_toggle)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	add_child(g)
	for o: Array in SHOWN:
		var l := Label.new()
		l.text = o[1]
		l.custom_minimum_size.x = 96
		g.add_child(l)
		var p := OptionButton.new()
		p.custom_minimum_size = Vector2(170, 28)
		var vals: Array = o[2] if not (o[2] as Array).is_empty() else [true, false]
		for k in vals.size():
			p.add_item(str(o[3][k]) if k < (o[3] as Array).size() else ("On" if vals[k] else "Off"))
		var id: String = o[0]
		p.item_selected.connect(func(k: int) -> void: options.set_value(id, vals[k]))
		g.add_child(p)
		_picks[id] = [p, vals]
		if id != "speed":
			_more.append_array([l, p] as Array[Control])
	var all := Button.new()
	all.text = "All options..."
	all.tooltip_text = "Creeps, loot, starting resources, win condition"
	all.pressed.connect(func() -> void: options.open())
	add_child(all)
	_more.append(all)
	options.changed.connect(sync)
	sync()
	_fold(false)


func _fold(open: bool) -> void:
	for c in _more:
		c.visible = open
	_toggle.text = "Less" if open else "More"


## Pulls the current values from the options panel into the dropdowns.
func sync() -> void:
	for id: String in _picks:
		var k: int = (_picks[id][1] as Array).find(options.values.get(id))
		(_picks[id][0] as OptionButton).select(maxi(k, 0))
