## The loader between Start and the first frame of a match: map name, the
## races, a progress bar with the current step (data, map, units, terrain,
## props, HUD, models) and a tip line that changes every few seconds.
## It lives under the tree root, not the scene, so it is put up on the
## Start click (match_launcher.gd, main_menu.gd), survives the scene change,
## and the match build (game_build.gd) moves the bar step by step and
## fades it out once the first frame is ready.
##   var ls = LoadingScreen.open(get_tree(), "Twin Hollows", "Red Ants vs Spiders")
##   ls.progress("Building terrain", 0.4)
##   ls.finish()
extends CanvasLayer

const MenuTips = preload("main_menu_tips.gd")

const NODE_NAME := "LoadingScreen"
const BG := Color("120c07")
const AMBER := Color("e8a33a")
const INK := Color("f2dcae")
const MUTED := Color("a8906a")
const TIP_SECONDS := 4.0
const FADE_SECONDS := 0.35

var title: Label
var race: Label
var bar: ProgressBar
var step: Label
var tip: Label
var _root: Control
var _rng := RandomNumberGenerator.new()
var _tip_index := -1
var _tip_left := TIP_SECONDS
var _closing := false


## The loader on screen, put up now if none is (one per tree).
static func open(tree: SceneTree, map_name := "", races := "") -> CanvasLayer:
	var ls := find(tree)
	if ls == null:
		ls = new()
		tree.root.add_child(ls)
	if not map_name.is_empty() or not races.is_empty():
		ls.set_info(map_name, races)
	return ls


## Start click: the loader goes up at once, two frames let it be drawn,
## then the match scene loads behind it. A second click while it is up
## does nothing. `settings` (match_settings.gd, may be null) names the map
## and races on the first frame.
static func go_to(tree: SceneTree, scene: String, settings: RefCounted = null) -> void:
	if find(tree) != null:
		return
	var ls := open(tree)
	if settings != null:
		ls.set_info(str(settings.map_name), "%s vs %s" % [str(settings.you).replace("_", " ").capitalize(),
			str(settings.ai).replace("_", " ").capitalize()])
	ls.progress("Starting", 0.02)
	await tree.process_frame
	await tree.process_frame
	tree.change_scene_to_file(scene)


static func find(tree: SceneTree) -> CanvasLayer:
	var n := tree.root.get_node_or_null(NODE_NAME)
	return n if n != null and not n.is_queued_for_deletion() and not n._closing else null


func _init() -> void:
	name = NODE_NAME
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(640, 0)
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(col)
	title = _label(col, "Preparing match", 34, INK)
	race = _label(col, "", 18, AMBER)
	bar = ProgressBar.new()
	bar.name = "Bar"
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(640, 18)
	bar.add_theme_stylebox_override("background", _box(Color(0, 0, 0, 0.6), MUTED))
	bar.add_theme_stylebox_override("fill", _box(AMBER, AMBER))
	col.add_child(bar)
	step = _label(col, "Starting", 15, MUTED)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	col.add_child(gap)
	tip = _label(col, "", 15, INK)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(640, 44)
	_next_tip()


func set_info(map_name: String, races: String) -> void:
	if not map_name.is_empty():
		title.text = map_name
	race.text = races


## Moves the bar to `frac` (0..1, never backwards) and names the step.
func progress(label: String, frac: float) -> void:
	bar.value = maxf(bar.value, clampf(frac, 0.0, 1.0) * 100.0)
	step.text = label


func fraction() -> float:
	return bar.value / 100.0


## Full bar, then fade out and free (the match is on screen underneath).
func finish() -> void:
	if _closing:
		return
	_closing = true
	progress("Ready", 1.0)
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, FADE_SECONDS)
	tw.tween_callback(queue_free)


func _process(delta: float) -> void:
	_tip_left -= delta
	if _tip_left <= 0.0:
		_next_tip()


func _next_tip() -> void:
	var t := MenuTips.next(_rng, _tip_index)
	_tip_index = t["index"]
	tip.text = t["text"]
	_tip_left = TIP_SECONDS


static func _label(parent: Control, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	return s
