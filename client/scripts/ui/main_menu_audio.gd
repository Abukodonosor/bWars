## Music and sound hooks of the main menu. Plays menu music and button
## sounds when their files exist and does nothing when they do not, so the
## game ships fine without audio. Drop files at the paths below to enable.
##
##   var a := MenuAudio.new(); add_child(a); a.music(); a.hover(); a.click()
extends Node

const MUSIC := "res://assets/audio/menu_music.ogg"
const HOVER := "res://assets/audio/ui_hover.ogg"
const CLICK := "res://assets/audio/ui_click.ogg"

var _music: AudioStreamPlayer
var _hover: AudioStreamPlayer
var _click: AudioStreamPlayer


func _ready() -> void:
	name = "MenuAudio"
	_music = _player(MUSIC, "Music", -8.0)
	_hover = _player(HOVER, "UI", -14.0)
	_click = _player(CLICK, "UI", -6.0)


func _player(path: String, bus: String, db: float) -> AudioStreamPlayer:
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStream
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else "Master"
	add_child(p)
	return p


func music() -> void:
	if _music != null and not _music.playing:
		_music.play()


func hover() -> void:
	if _hover != null:
		_hover.play()


func click() -> void:
	if _click != null:
		_click.play()
