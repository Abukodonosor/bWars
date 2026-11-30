## F6 in a sandbox or a match against bots: the tuning sliders over the
## running match. "Apply live" uses the sim's live hook when it has one
## (Command.debug_tuning in a sandbox, else World.set_tuning, both from
## Agent BC's tuning layer); "Restart with these" relaunches the match with
## the values in its --rules (works with any sim that reads Rules.tuning).
## Never offered in a match with other humans.
extends PanelContainer

const TuningView = preload("res://scripts/tuning_view.gd")
const TuningSliders = preload("res://scripts/ui/tuning_sliders.gd")
const SimContract = preload("res://scripts/sim_contract.gd")
const Launcher = preload("res://scripts/match_launcher.gd")
const World = preload("res://sim/world.gd")

const KEY := KEY_F6

## The match (game.gd).
var g: Node
var sliders: TuningSliders
var _live: Button
var _note: Label


## Adds the panel to the HUD root when the match allows it; null otherwise.
static func attach(game: Node) -> Control:
	if not allowed(game):
		return null
	var p := new()
	p.g = game
	game.hud.get_node("Root").add_child(p)
	return p


## Sandbox, or a local match where every other player is a bot.
static func allowed(game: Node) -> bool:
	if game.world == null:
		return false
	if game.world.sandbox:
		return true
	for r: Dictionary in game.lobby:
		if str(r.get("kind", "")) == "human" and int(r.get("player", 0)) != 0:
			return false
	return game.ai != null or game.bot_scheduler != null


func _ready() -> void:
	name = "TuningLive"
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.035, 0.02, 0.92)
	sb.border_color = Color("c9a24a")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "Tuning (F6)"
	title.add_theme_color_override("font_color", Color("ffcf5a"))
	box.add_child(title)
	sliders = TuningSliders.new()
	box.add_child(sliders)
	sliders.build(_current(), true)
	var row := HBoxContainer.new()
	box.add_child(row)
	_live = _button(row, "Apply live", _apply_live)
	_button(row, "Restart with these", _restart)
	_button(row, "Close", func() -> void: visible = false)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 13)
	_note.add_theme_color_override("font_color", Color("a8906a"))
	box.add_child(_note)
	_live.disabled = not can_apply_live()
	_note.text = "" if can_apply_live() else "Live changes need the sim's tuning hook: restart instead."


func _button(row: HBoxContainer, t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.name = t.replace(" ", "")
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	row.add_child(b)
	return b


## The match's tuning (Rules.tuning_values when the sim has it).
func _current() -> Dictionary:
	var r = g.world.rules
	if r != null and r.has_method("tuning_values"):
		return r.tuning_values()
	return {}


func can_apply_live() -> bool:
	return (g.world.sandbox and SimContract.has_func("debug_tuning")) or g.world.has_method("set_tuning")


func _apply_live() -> void:
	var v := TuningView.sanitize(sliders.values)
	var cmd: Variant = SimContract.command("debug_tuning", [g.world.tick + 1, 0, v]) if g.world.sandbox else null
	if cmd != null:
		g.world.issue(cmd)
	elif g.world.has_method("set_tuning"):
		g.world.set_tuning(v)
	var secs: int = g.world.tick / World.TICK_RATE
	_note.text = "Applied at %d:%02d" % [secs / 60, secs % 60]


## Relaunch with the match's flags and these values in --rules.
func _restart() -> void:
	var args := PackedStringArray()
	var patch := {}
	for a: String in g._args:
		if a.begins_with("--rules="):
			var j: Variant = JSON.parse_string(a.substr(8))
			if j is Dictionary:
				patch = j
		else:
			args.append(a)
	patch["tuning"] = TuningView.non_default(sliders.values)
	args.append("--rules=%s" % JSON.stringify(patch, "", true))
	Launcher.set_args(args)
	g.get_tree().paused = false
	g.get_tree().change_scene_to_file(Launcher.GAME_SCENE)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY:
		visible = not visible
		get_viewport().set_input_as_handled()
