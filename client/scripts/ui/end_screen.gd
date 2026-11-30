## End of match: first the big GAME OVER announcement (end_announce.gd, 2 s,
## click / Enter / Esc skip it), then a centred panel of fixed width (WIDTH,
## its height clamped to the screen): the result banner (end_banner.gd), the
## result line, the why-line ("Enemy lost all buildings"), the match time
## and the winner's race emblem, the stats table (end_stats_table.gd: one
## row per stat, one column per player) and the buttons: Keep watching /
## Play again / Main menu, then Back to lobby / Watch replay / Quit.
## Defeat uses the same layout with a red frame. Enter = Play again, Esc =
## Keep watching. Lives on its own CanvasLayer above every HUD widget
## (match_end.gd puts it there), so nothing in the HUD can cover it.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const EndBanner = preload("res://scripts/ui/end_banner.gd")
const EndAnnounce = preload("res://scripts/ui/end_announce.gd")
const EndStatsTable = preload("res://scripts/ui/end_stats_table.gd")

signal keep_watching
signal main_menu
signal play_again
signal back_to_lobby
signal watch_replay

const RESULT_TEXT := {"victory": "VICTORY", "defeat": "DEFEAT", "draw": "DRAW", "error": "MATCH ENDED"}
const DEFAULT_REASON := {"victory": "The enemy colony has fallen.", "defeat": "Your colony has been destroyed.",
	"draw": "No colony survived.", "error": "The match stopped."}
## Why the match ended, from the loser's defeat code (win_conditions.gd), as
## seen by the winner and by the loser; %d = minutes without a main base.
const WHY := {"all_buildings_destroyed": ["Enemy lost all buildings.", "You lost all your buildings."],
	"baseless": ["Enemy had no main base for %d minutes.", "You had no main base for %d minutes."]}
const WIDTH := 760.0
const MARGIN := 24.0
const RED := Color("c0463a")

var announce: EndAnnounce
var banner: EndBanner
## The banner label (ui_flow_test reads _title.text).
var _title: Label:
	get: return banner.title
var _panel: Control
var _frame: PanelContainer
var _reason: Label
var _why: Label
var _time: Label
var _emblem: TextureRect
var _emblem_ring: Panel
var _table: EndStatsTable
var _replay: Button
## Last info passed to show_end (tests and a re-show after Keep watching).
var info: Dictionary = {}


## Built in _init so it works before (or without) entering the tree.
func _init() -> void:
	theme = Style.menu_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_panel = Control.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(center)
	var box := Style.panel(center, WIDTH)
	_frame = box.get_parent()
	_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 10)
	banner = EndBanner.new()
	banner.name = "Banner"
	banner.custom_minimum_size = Vector2(560, 100)
	box.add_child(banner)
	_build_lines(box)
	_table = EndStatsTable.new()
	_table.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_table)
	var row1 := Style.button_row(box)
	_button(row1, "Keep watching", "KeepWatching", keep_watching)
	_button(row1, "Play again", "PlayAgain", play_again, true)
	_button(row1, "Main menu", "MainMenu", main_menu)
	var row2 := Style.button_row(box)
	_button(row2, "Back to lobby", "BackToLobby", back_to_lobby, false, true)
	_replay = _button(row2, "Watch replay", "WatchReplay", watch_replay, false, true)
	var quit := _button(row2, "Quit", "Quit", Signal(), false, true)
	quit.pressed.connect(func() -> void: get_tree().quit())
	var hint := Style.text("Enter: play again    Esc: keep watching", true, 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	announce = EndAnnounce.new()
	announce.name = "Announce"
	add_child(announce)
	announce.finished.connect(func() -> void: _panel.visible = true)


## Emblem beside three full-width lines: result, why, match time. The lines
## fill the row and keep a minimum width, so they never wrap per letter.
func _build_lines(box: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	_emblem_ring = Panel.new()
	_emblem_ring.custom_minimum_size = Vector2(56, 56)
	_emblem_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_emblem_ring)
	_emblem = TextureRect.new()
	_emblem.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["offset_left", "offset_top"]:
		_emblem.set(side, 7)
	for side in ["offset_right", "offset_bottom"]:
		_emblem.set(side, -7)
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem_ring.add_child(_emblem)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 2)
	head.add_child(lines)
	_reason = _line(lines, "Reason", 22, false)
	_why = _line(lines, "Why", 17, false)
	_time = _line(lines, "MatchTime", 16, true)


static func _line(parent: Control, n: String, size: int, muted: bool) -> Label:
	var l := Style.text("", muted, size)
	l.name = n
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 420.0
	parent.add_child(l)
	return l


func _button(row: HBoxContainer, t: String, n: String, sig: Signal, primary := false, small := false) -> Button:
	var b := Style.button(t, func() -> void:
		if sig.is_null():
			return
		if sig == keep_watching:
			visible = false
		sig.emit(), primary)
	b.name = n
	# HUD rule (tools/check_cta.py): no HUD button takes keyboard focus, so
	# Space / Enter in the match can never press one by accident.
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(220, 52) if primary else (Vector2(150, 36) if small else Vector2(190, 46))
	if small:
		b.add_theme_font_size_override("font_size", 16)
	row.add_child(b)
	return b


## Old entry point (result + the local stats dict): kept for callers and tests.
func show_result(result: String, stats: Dictionary) -> void:
	show_end({"result": result, "time": int(stats.get("time", 0))})


## info: result (victory|defeat|draw|error), reason, time (s), and for the
## table: world, stats (MatchStats), players, names, winners, local;
## emblem (Texture2D) + emblem_color; replay (bool); announce (default true).
func show_end(new_info: Dictionary) -> void:
	info = new_info
	var result := str(info.get("result", "draw"))
	banner.set_result(result, RESULT_TEXT.get(result, "MATCH ENDED"))
	var reason := str(info.get("reason", ""))
	_reason.text = DEFAULT_REASON.get(result, "")
	_why.text = why_text(result, reason, info.get("world"))
	if result == "error":
		_reason.text = "MATCH ENDED: error: " + (reason if not reason.is_empty() else _reason.text)
		_why.text = ""
	elif not WHY.has(reason) and not reason.is_empty():
		_reason.text = reason   # a sentence already (e.g. "Your colony has been destroyed. Your allies play on.")
	_why.visible = not _why.text.is_empty()
	var t := int(info.get("time", 0))
	_time.text = "Match time %02d:%02d" % [t / 60, t % 60]
	var tex: Texture2D = info.get("emblem")
	_emblem.texture = tex
	_emblem_ring.visible = tex != null
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.02, 0.95)
	sb.border_color = info.get("emblem_color", Style.GOLD)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(32)
	_emblem_ring.add_theme_stylebox_override("panel", sb)
	var frame := (_frame.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	frame.border_color = RED if result in ["defeat", "error"] else Style.BORDER
	_frame.add_theme_stylebox_override("panel", frame)
	_fit()
	_table.visible = info.has("stats")
	if info.has("stats"):
		_table.fill(info.get("world"), info["stats"], info.get("players", [] as Array[int]),
			info.get("names", {}), info.get("winners", []), int(info.get("local", 0)))
	_replay.visible = bool(info.get("replay", false))
	visible = true
	if bool(info.get("announce", true)):
		_panel.visible = false
		announce.play(result, RESULT_TEXT.get(result, "MATCH ENDED") if result != "error" else "error")
	else:
		_panel.visible = true


## The why-line from the loser's defeat code, from the local side.
static func why_text(result: String, reason: String, world) -> String:
	if not WHY.has(reason):
		return ""
	var t: String = WHY[reason][0 if result == "victory" else 1]
	if t.contains("%d"):
		var secs: int = int(world.rules.baseless_seconds) if world != null and world.get("rules") != null else 300
		t = t % maxi(1, secs / 60)
	return t


## Width fixed, never wider than the screen (minus a margin).
func _fit() -> void:
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1600, 900)
	_frame.custom_minimum_size.x = minf(WIDTH, vp.x - 2.0 * MARGIN)


## The panel is up (the announcement finished or was skipped).
func panel_shown() -> bool:
	return visible and _panel.visible


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not panel_shown() or k == null or not k.pressed or k.echo:
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		play_again.emit()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE:
		visible = false
		keep_watching.emit()
		get_viewport().set_input_as_handled()
