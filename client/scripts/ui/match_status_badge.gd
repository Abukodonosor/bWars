## Top-bar status next to the clock: "Match over" once the match ended for
## the local player, or the baseless countdown ("No base: 4:12 left", red,
## pulsing) between the sim's baseless_started and baseless_cleared events.
## The countdown runs off world.tick so it pauses with the sim.
extends Label

const World = preload("res://sim/world.gd")

const RED := Color("ff4a3a")
const MUTED := Color("c9b48a")

var world
## Tick the baseless countdown runs out at; -1 = not baseless.
var deadline_tick := -1
var over := false
var _t := 0.0


## Adds the badge to the top bar's clock row.
static func attach(hud: Node) -> Label:
	var b := new()
	b.name = "MatchStatus"
	b.world = hud.world
	var row: Node = hud.top_strip.clock_bar.get_child(0)
	row.add_child(b)
	return b


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_font_size_override("font_size", 18)
	add_theme_constant_override("outline_size", 4)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))


func set_over() -> void:
	over = true
	deadline_tick = -1
	text = "Match over"
	tooltip_text = "The match has ended"
	add_theme_color_override("font_color", MUTED)
	modulate.a = 1.0
	visible = true


func start_baseless(seconds_left_: float) -> void:
	if over or world == null:
		return
	deadline_tick = world.tick + roundi(seconds_left_ * World.TICK_RATE)
	tooltip_text = "You have no base left: build one before the time runs out or you lose"
	add_theme_color_override("font_color", RED)
	visible = true
	_refresh()


func clear_baseless() -> void:
	deadline_tick = -1
	if not over:
		visible = false


func seconds_left() -> int:
	if deadline_tick < 0 or world == null:
		return -1
	return maxi(0, ceili(float(deadline_tick - world.tick) / World.TICK_RATE))


func _refresh() -> void:
	var s := seconds_left()
	text = "No base: %d:%02d left" % [s / 60, s % 60]


func _process(delta: float) -> void:
	if deadline_tick < 0 or over:
		return
	_t += delta
	modulate.a = 0.55 + 0.45 * absf(sin(_t * 3.0))
	_refresh()
