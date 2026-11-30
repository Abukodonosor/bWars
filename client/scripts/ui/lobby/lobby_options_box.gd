## Lobby game options in one box of fixed height (it never moves the slot
## list): Speed always shown, and one "Advanced options" toggle that shows
## every other option at once in four small groups (two columns). The toggle
## state is remembered in user://settings.cfg [lobby] advanced_open (default
## open). Fog of war is not here: it is always Standard. Values live in the menu's MatchOptionsPanel (`options`), which
## saves and launches them; this box only edits them.
extends VBoxContainer

const MatchOptions = preload("res://scripts/ui/match_options.gd")
const Settings = preload("res://scripts/settings.gd")
const LT = preload("res://scripts/ui/lobby/lobby_theme.gd")
const ResBadges = preload("res://scripts/ui/res_badges.gd")

## Emitted by "Handicap (all slots)": the screen applies it to every slot.
signal handicap_all(pct: int)

const SECTION := "lobby"
const KEY := "advanced_open"
const HEIGHT := 312.0
## [group header, option ids]; "handicap_all" is the lobby-only row.
const GROUPS := [["Game", ["win", "survive_minutes", "tuning"]], ["World", ["day_night", "raids"]],
	["Heroes and loot", ["heroes", "hero_level", "loot"]], ["Start", ["resources", "handicap_all"]]]
const HANDICAPS: Array[int] = [100, 90, 80, 70, 60, 50]

var options: Control
var _controls := {}
var _advanced: GridContainer
var _toggle: CheckButton
var _syncing := false


func setup(options_panel: Control) -> void:
	options = options_panel
	custom_minimum_size = Vector2(666, HEIGHT)
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	add_child(head)
	head.add_child(LT.caps("Game options"))
	_row(head, MatchOptions.option("speed"), 150.0)
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(pad)
	_toggle = CheckButton.new()
	_toggle.text = "Advanced options"
	_toggle.tooltip_text = "Show every option at once"
	head.add_child(_toggle)
	_advanced = GridContainer.new()
	_advanced.columns = 2
	_advanced.add_theme_constant_override("h_separation", 18)
	_advanced.add_theme_constant_override("v_separation", 6)
	add_child(_advanced)
	for g: Array in GROUPS:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		box.add_child(LT.caps(g[0], Color("c9a24a"), LT.SMALL))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		box.add_child(grid)
		for id: String in g[1]:
			if id == "handicap_all":
				_handicap_row(grid)
			else:
				_row(grid, MatchOptions.option(id), 120.0, true)
		_advanced.add_child(box)
	_toggle.button_pressed = _load_open()
	_toggle.toggled.connect(_set_open)
	_advanced.visible = _toggle.button_pressed
	options.changed.connect(sync)
	sync()


## A label + control for one MatchOptions entry ([id, label, kind, range, tip, key]).
func _row(parent: Container, o: Array, w: float, labelled := false) -> void:
	if o.is_empty():
		return
	var id: String = o[0]
	if labelled:
		var l := Label.new()
		l.text = _short(str(o[1]))
		l.tooltip_text = str(o[4]) if not str(o[4]).is_empty() else str(o[1])
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.custom_minimum_size.x = 132
		parent.add_child(ResBadges.lead(l, id))
	var c: Control
	match str(o[2]):
		"enum":
			var p := OptionButton.new()
			for v: String in o[3]:
				p.add_item(MatchOptions.label_of(v))
			p.item_selected.connect(func(k: int) -> void: _apply(id, o[3][k]))
			c = p
		"bool":
			var b := CheckBox.new()
			b.text = "On"
			b.toggled.connect(func(on: bool) -> void: _apply(id, on))
			c = b
		_:
			var s := SpinBox.new()
			s.min_value = o[3][0]
			s.max_value = o[3][1]
			s.step = o[3][2]
			s.value_changed.connect(func(v: float) -> void: _apply(id, int(v)))
			c = s
	c.custom_minimum_size = Vector2(w if str(o[2]) == "enum" else 110.0, 28)
	c.tooltip_text = str(o[4]) if not str(o[4]).is_empty() else str(o[1])
	parent.add_child(c)
	_controls[id] = c


func _handicap_row(grid: GridContainer) -> void:
	var l := Label.new()
	l.text = "Handicap (all)"
	grid.add_child(l)
	var p := OptionButton.new()
	p.add_item("Per slot")
	for h in HANDICAPS:
		p.add_item("%d%%" % h)
	p.custom_minimum_size = Vector2(110, 28)
	p.tooltip_text = "Set every slot's handicap at once (rows can still differ)"
	p.item_selected.connect(func(k: int) -> void:
		if k > 0:
			handicap_all.emit(HANDICAPS[k - 1])
		p.select(0))
	grid.add_child(p)


## Long option labels shortened for the two-column box (tooltip keeps all).
static func _short(label: String) -> String:
	return label.replace("Starting resources (%)", "Resources (%)").replace("Raids and neutral pressure", "Raids") \
		.replace("Survive (minutes)", "Survive (min)").replace("Hero max level", "Hero level")


func _apply(id: String, v: Variant) -> void:
	if not _syncing:
		options.set_value(id, v)


## Pulls the current values from the options panel into the controls.
func sync() -> void:
	_syncing = true
	for id: String in _controls:
		var v: Variant = options.values.get(id)
		var c: Control = _controls[id]
		if c is OptionButton:
			(c as OptionButton).select(maxi(0, (MatchOptions.option(id)[3] as Array).find(v)))
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(v)
		elif c is SpinBox:
			(c as SpinBox).value = float(v)
	_syncing = false


func _set_open(open: bool) -> void:
	_advanced.visible = open
	var cfg := ConfigFile.new()
	cfg.load(Settings.path)
	cfg.set_value(SECTION, KEY, open)
	cfg.save(Settings.path)


static func _load_open() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(Settings.path)
	return bool(cfg.get_value(SECTION, KEY, true))
