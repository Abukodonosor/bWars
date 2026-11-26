## Menu layout at 1280x720, 1600x900 and 1920x1080: no visible control of
## the main menu, match setup, custom games or options leaves the screen,
## and START is inside it. Screens are laid out in a holder of each size
## (containers are sorted by hand, so no frame or window is needed).
extends "res://sim/tests/test_case.gd"

const MainMenu = preload("res://scripts/ui/main_menu.gd")
const MatchSetup = preload("res://scripts/ui/match_setup.gd")
const CustomGames = preload("res://scripts/ui/custom_games.gd")
const OptionsPanel = preload("res://scripts/ui/options_panel.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const Settings = preload("res://scripts/settings.gd")

const SIZES: Array[Vector2] = [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]


## Sorts every container top-down (twice: minimum sizes settle on pass two).
static func force_layout(n: Node) -> void:
	for _pass in 2:
		_sort(n)


static func _sort(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort(c)


## Visible controls outside `screen` (scroll contents are clipped by design,
## so only the ScrollContainer itself is checked).
static func outside(n: Node, screen: Rect2, out: Array[String]) -> void:
	if n is Control:
		var c := n as Control
		if not c.visible:
			return
		var r := c.get_global_rect()
		if r.size.x > 0 and r.size.y > 0 and not screen.grow(1.0).encloses(r):
			out.append("%s %s" % [c.get_path(), r])
	if n is ScrollContainer:
		return
	for k in n.get_children():
		outside(k, screen, out)


func _holder(size: Vector2) -> Control:
	var h := Control.new()
	h.position = Vector2.ZERO
	h.size = size
	(Engine.get_main_loop() as SceneTree).root.add_child(h)
	return h


func _check_screen(make: Callable, label: String) -> void:
	for s in SIZES:
		var h := _holder(s)
		var screen: Control = make.call(h)
		h.size = s
		force_layout(h)
		var bad: Array[String] = []
		outside(h, Rect2(Vector2.ZERO, s), bad)
		check(bad.is_empty(), "%s at %s: %s" % [label, s, bad.slice(0, 3)])
		if screen is MatchSetup:
			var r := (screen as MatchSetup).start_button.get_global_rect()
			check(Rect2(Vector2.ZERO, s).encloses(r), "START inside at %s (%s)" % [s, r])
		h.free()


func test_main_menu_fits() -> void:
	Settings.path = "user://test_menu_layout.cfg"
	var make := func(h: Control) -> Control:
		var m := MainMenu.new()
		h.add_child(m)
		return m
	_check_screen(make, "main menu")


func test_match_setup_fits_and_start_is_visible() -> void:
	Settings.path = "user://test_menu_layout.cfg"
	var choices := Choices.load_all()
	var make := func(h: Control) -> Control:
		var m := MatchSetup.new()
		h.add_child(m)
		m.setup(choices)
		return m
	_check_screen(make, "match setup")


func test_custom_games_fit() -> void:
	var modes: Array = Choices.load_all()["modes"]
	var make := func(h: Control) -> Control:
		var c := CustomGames.new()
		h.add_child(c)
		c.setup(modes)
		return c
	_check_screen(make, "custom games")


func test_options_fit() -> void:
	Settings.path = "user://test_menu_layout.cfg"
	var make := func(h: Control) -> Control:
		var o := OptionsPanel.new()
		h.add_child(o)
		o.setup()
		return o
	_check_screen(make, "options")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_menu_layout.cfg"))
