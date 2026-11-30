## First-launch Controls card: the ten keys a new player needs, once
## (remembered in [hints] controls_seen). Opens over the first real match;
## Got it, Enter or Esc closes it. The F12 help panel has the full list.
extends PanelContainer

const Style = preload("res://scripts/ui/menu_style.gd")
const Settings = preload("beginner_settings.gd")

const KEYS := [["B", "Build menu (with a worker selected)"], ["A", "Attack: click an enemy or the ground"],
	["S", "Stop"], ["H", "Hold position"], ["Tab", "Next group in a mixed selection"],
	["F", "Follow a unit (or double right-click it)"], ["Ctrl+1", "Make control group 1 (1 recalls it)"],
	["F8", "Select an idle worker"], ["E", "Evolve panel"], ["T", "Evolution Tree"]]


static func attach(game: Node, force := false) -> Control:
	if not Settings.allowed(game) and not force:
		return null
	if not force and bool(Settings.get_value("controls_seen", false)):
		return null
	var c := new()
	game.hud.get_node("Root").add_child(c)
	return c


func _ready() -> void:
	name = "ControlsCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.045, 0.03, 0.96)
	sb.border_color = Style.BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(Style.title("Controls", 34))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for k: Array in KEYS:
		var key := Label.new()
		key.text = k[0]
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		key.add_theme_color_override("font_color", Style.GOLD)
		key.add_theme_font_size_override("font_size", 18)
		grid.add_child(key)
		grid.add_child(Style.text(k[1], false, 17))
	box.add_child(Style.text("Right-click: move, attack or gather. F12: every key and the glossary.", true, 15))
	var row := Style.button_row(box)
	var ok := Style.button("Got it", close, true)
	ok.name = "GotIt"
	# HUD rule (tools/check_cta.py): HUD buttons never take keyboard focus.
	ok.focus_mode = Control.FOCUS_NONE
	ok.custom_minimum_size = Vector2(200, 50)
	row.add_child(ok)


func close() -> void:
	Settings.set_value("controls_seen", true)
	queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
		close()
		get_viewport().set_input_as_handled()
