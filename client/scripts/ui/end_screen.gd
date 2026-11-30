## End of match: first the big GAME OVER announcement (end_announce.gd, 2 s,
## click / Enter / Esc skip it), then a centred dark panel with the result
## banner (end_banner.gd), the reason, the match time, the winner's race
## emblem, the per-player stats table (end_stats_table.gd) and the buttons.
## Enter = Play again, Esc = Keep watching. Lives on its own CanvasLayer
## above every HUD widget (match_end.gd puts it there), so nothing added to
## the HUD later can cover it or eat its clicks.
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

var announce: EndAnnounce
var banner: EndBanner
## The banner label (ui_flow_test reads _title.text).
var _title: Label:
	get: return banner.title
var _panel: Control
var _reason: Label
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
	var holder := VBoxContainer.new()
	center.add_child(holder)
	var box := Style.panel(holder, 720.0)
	box.add_theme_constant_override("separation", 12)
	banner = EndBanner.new()
	banner.name = "Banner"
	box.add_child(banner)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	_emblem_ring = Panel.new()
	_emblem_ring.custom_minimum_size = Vector2(64, 64)
	head.add_child(_emblem_ring)
	_emblem = TextureRect.new()
	_emblem.set_anchors_preset(Control.PRESET_FULL_RECT)
	_emblem.offset_left = 8
	_emblem.offset_top = 8
	_emblem.offset_right = -8
	_emblem.offset_bottom = -8
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem_ring.add_child(_emblem)
	var lines := VBoxContainer.new()
	head.add_child(lines)
	_reason = Style.text("", false, 20)
	_reason.name = "Reason"
	lines.add_child(_reason)
	_time = Style.text("", true, 16)
	_time.name = "MatchTime"
	lines.add_child(_time)
	_table = EndStatsTable.new()
	var tc := CenterContainer.new()
	tc.add_child(_table)
	box.add_child(tc)
	var row1 := Style.button_row(box)
	_button(row1, "Play again", "PlayAgain", play_again, true)
	_button(row1, "Back to lobby", "BackToLobby", back_to_lobby)
	_button(row1, "Main menu", "MainMenu", main_menu)
	var row2 := Style.button_row(box)
	_button(row2, "Keep watching", "KeepWatching", keep_watching)
	_replay = _button(row2, "Watch replay", "WatchReplay", watch_replay)
	var hint := Style.text("Enter: play again    Esc: keep watching", true, 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	announce = EndAnnounce.new()
	announce.name = "Announce"
	add_child(announce)
	announce.finished.connect(func() -> void: _panel.visible = true)


func _button(row: HBoxContainer, t: String, n: String, sig: Signal, primary := false) -> Button:
	var b := Style.button(t, func() -> void:
		if sig == keep_watching:
			visible = false
		sig.emit(), primary)
	b.name = n
	# HUD rule (tools/check_cta.py): no HUD button takes keyboard focus, so
	# Space / Enter in the match can never press one by accident.
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(220, 52) if primary else Vector2(180, 44)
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
	_reason.text = reason if not reason.is_empty() else DEFAULT_REASON.get(result, "")
	if result == "error":
		_reason.text = "MATCH ENDED: error: " + _reason.text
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
