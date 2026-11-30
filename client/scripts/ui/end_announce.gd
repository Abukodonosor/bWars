## The moment a match ends for the local player: a big centred GAME OVER
## with VICTORY / DEFEAT / DRAW under it for SECONDS, then `finished`
## (the end panel follows). A click, Enter or Esc skips it. Sound hook:
## plays assets/audio/end_<kind>.ogg when the file exists and always emits
## `sound` so a future audio bus can listen.
extends Control

signal finished
signal sound(kind: String)

const Style = preload("res://scripts/ui/menu_style.gd")

const SECONDS := 2.0
const AUDIO := "res://assets/audio/end_%s.ogg"
const COLORS := {"victory": Color("ffcf5a"), "defeat": Color("c0605a"), "draw": Color("f2dcae"),
	"error": Color("e8473a")}

var _head: Label
var _sub: Label
var _left := 0.0
var _player: AudioStreamPlayer


## Built in _init so it works before (or without) entering the tree.
func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)
	_head = _big("GAME OVER", 64, Style.TEXT)
	box.add_child(_head)
	_sub = _big("", 110, Style.GOLD)
	box.add_child(_sub)
	_player = AudioStreamPlayer.new()
	add_child(_player)


func _big(t: String, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 14)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	return l


## kind: victory | defeat | draw | error; text: the second line.
func play(kind: String, text: String) -> void:
	_head.text = "MATCH ENDED" if kind == "error" else "GAME OVER"
	_sub.text = text
	_sub.add_theme_color_override("font_color", COLORS.get(kind, Style.TEXT))
	_sub.add_theme_font_size_override("font_size", 56 if kind == "error" else 110)
	_left = SECONDS
	modulate.a = 0.0
	visible = true
	sound.emit(kind)
	var path := AUDIO % kind
	if ResourceLoader.exists(path):
		_player.stream = load(path)
		_player.play()


func is_playing() -> bool:
	return visible and _left > 0.0


func skip() -> void:
	if visible:
		_left = 0.0
		visible = false
		finished.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	# Quick fade in, hold, fade out over the last quarter second.
	modulate.a = clampf(minf((SECONDS - _left) * 5.0, _left * 4.0), 0.0, 1.0)
	if _left <= 0.0:
		skip()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		skip()
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if visible and k != null and k.pressed and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_SPACE]:
		skip()
		get_viewport().set_input_as_handled()
