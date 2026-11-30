## Autoload MatchLauncher: the single owner of the next match's settings.
## The menu calls launch() with a MatchSettings (or launch_args() with raw
## flags for Watch Demo / Sandbox); game.gd reads MatchLauncher.args() when
## the match scene starts. Storage is static so scripts that preload this
## file (headless tests, game.gd) see the same values as the autoload.
extends Node

const MatchSettings = preload("res://scripts/ui/match_settings.gd")
const GAME_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/start_menu.tscn"
const LoadingScreen = preload("res://scripts/ui/loading_screen.gd")

## The settings of the next / running match (null for a raw-flags launch).
static var settings: RefCounted = null
static var _args := PackedStringArray()
## Command-line match flags are honoured once, at boot; a later return to
## the menu must not relaunch them.
static var _boot_checked := false


static func args() -> PackedStringArray:
	return _args


static func set_settings(s: RefCounted) -> void:
	settings = s
	_args = s.to_args()


static func set_args(a: PackedStringArray) -> void:
	settings = null
	_args = a


## True once: the process was started with match flags (godot -- --map=...).
static func boot_args_pending() -> bool:
	if _boot_checked:
		return false
	_boot_checked = true
	var a := OS.get_cmdline_user_args()
	if Array(a).any(func(x: String) -> bool: return x.begins_with("--map") or x in ["--demo", "--arena", "--tour"]):
		set_args(a)
		return true
	return false


func launch(s: RefCounted) -> void:
	set_settings(s)
	_go()


func launch_args(a: PackedStringArray) -> void:
	set_args(a)
	_go()


## Same settings again (end screen Play Again, pause menu Restart).
func relaunch() -> void:
	_go()


func to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(MENU_SCENE)


## The loader goes up on the click, before any heavy work (loading_screen.gd).
func _go() -> void:
	get_tree().paused = false
	LoadingScreen.go_to(get_tree(), GAME_SCENE, settings)
