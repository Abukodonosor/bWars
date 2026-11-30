## A command card slot: a vector icon, a hotkey badge, and a label. Icons are
## drawn, not textures, so the card reads cleanly before icon art exists.
extends Button

enum Icon { NONE, MOVE, STOP, GATHER, MUTATE, BACK, UNIT, ATTACK, BUILD, BURROW, STRUCTURE, HOLD, PATROL }
const Tooltip = preload("tooltip.gd")
const IconLibrary = preload("icon_library.gd")
const CostRow = preload("cost_row.gd")
const ResBadges = preload("res_badges.gd")
const CardTags = preload("card_tags.gd")

const AMBER := Color("e8a33a")
const INK := Color("f2dcae")

var icon_kind: Icon = Icon.NONE
var hotkey := ""
## Short text drawn as the icon for Icon.UNIT (target unit initials).
var glyph := ""
## Action id and argument passed back to the command card.
var action := ""
var arg := ""
## Resource cost drawn in the corner (build/mutate/train slots), or empty.
var cost: Dictionary = {}
## The local player's resources, so short costs draw red (set_cost).
var have: Dictionary = {}
## WC3-style tooltip content (see tooltip.gd), or empty.
var tip: Dictionary = {}
## Lit while its mode is armed (input_mode.gd).
var active := false


func _ready() -> void:
	theme_type_variation = &"CommandButton"
	custom_minimum_size = Vector2(66, 66)
	focus_mode = Control.FOCUS_NONE
	# WC3: a slot acts on mouse-down, so a refresh can never eat the click.
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	vertical_icon_alignment = VERTICAL_ALIGNMENT_BOTTOM
	alignment = HORIZONTAL_ALIGNMENT_CENTER


func configure(kind: Icon, label: String, key: String, action_id: String, action_arg: String = "", unit_glyph: String = "") -> void:
	icon_kind = kind
	set_meta("movement", "")   # the hero summon page sets it after configure
	text = ""
	hotkey = key
	action = action_id
	arg = action_arg
	glyph = unit_glyph
	set_meta("label", label)
	visible = true
	queue_redraw()


func clear_slot() -> void:
	icon_kind = Icon.NONE
	set_meta("tag", "")
	action = ""
	active = false
	cost = {}
	tip = {}
	tooltip_text = ""
	# `disabled` is NOT touched here: the card rebuilds every 0.25 s, and
	# flipping a button to disabled mid-click cancels the press (Godot resets
	# press state), so mouse clicks were lost and only hotkeys worked.
	# command_card.refresh() disables slots left empty after the rebuild.
	queue_redraw()


func _draw() -> void:
	if icon_kind == Icon.NONE:
		return
	var c := size / 2.0 + Vector2(0, -6)
	var col := INK if not disabled else Color("5e5140")
	var accent := AMBER if not disabled else Color("5e5140")
	# Generated icon art when the set has one for this slot (icon_library.gd);
	# the vector glyphs below stay as the fallback.
	var icon_tex := _icon_texture()
	if icon_tex != null:
		draw_texture_rect(icon_tex, icon_rect(), false)
	match Icon.NONE if icon_tex != null else icon_kind:
		Icon.MOVE:
			draw_line(c + Vector2(-14, 8), c + Vector2(10, -10), col, 4.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(14, -14), c + Vector2(1, -12), c + Vector2(12, -1)]), col)
		Icon.STOP:
			draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), Color("c8402f") if not disabled else col)
			draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), Color(0, 0, 0, 0.5), false, 2.0)
		Icon.GATHER:
			# Pick over a crystal.
			draw_colored_polygon(PackedVector2Array([c + Vector2(4, 0), c + Vector2(12, 8), c + Vector2(4, 16), c + Vector2(-4, 8)]), Color("5cb8ff") if not disabled else col)
			draw_line(c + Vector2(-12, 10), c + Vector2(6, -10), col, 3.0, true)
			draw_arc(c + Vector2(6, -10), 9.0, PI * 0.75, PI * 1.75, 12, accent, 3.0, true)
		Icon.MUTATE:
			# Double helix: the mutation economy's mark.
			var a := PackedVector2Array()
			var b := PackedVector2Array()
			for i in 17:
				var y := -14.0 + i * 1.75
				a.append(c + Vector2(sin(i * 0.45) * 9.0, y))
				b.append(c + Vector2(-sin(i * 0.45) * 9.0, y))
			draw_polyline(a, accent, 3.0, true)
			draw_polyline(b, col, 3.0, true)
		Icon.BACK:
			draw_line(c + Vector2(12, 0), c + Vector2(-8, 0), col, 4.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-14, 0), c + Vector2(-4, -9), c + Vector2(-4, 9)]), col)
		Icon.ATTACK:
			# Crossed mandibles.
			draw_arc(c + Vector2(-5, 2), 12.0, -PI * 0.55, PI * 0.05, 10, col, 3.5, true)
			draw_arc(c + Vector2(5, 2), 12.0, PI * 0.95, PI * 1.55, 10, Color("e8473a") if not disabled else col, 3.5, true)
		Icon.BUILD:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 2), c + Vector2(0, -12), c + Vector2(13, 2)]), accent)
			draw_rect(Rect2(c + Vector2(-9, 2), Vector2(18, 11)), col)
			draw_rect(Rect2(c + Vector2(-3, 6), Vector2(6, 7)), Color(0, 0, 0, 0.6))
		Icon.HOLD:
			# Shield: stand your ground.
			draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -12), c + Vector2(11, -12),
				c + Vector2(11, 0), c + Vector2(0, 13), c + Vector2(-11, 0)]), accent)
			draw_line(c + Vector2(0, -9), c + Vector2(0, 8), Color(0, 0, 0, 0.5), 3.0)
		Icon.BURROW:
			draw_line(c + Vector2(-14, 6), c + Vector2(14, 6), accent, 3.0)
			draw_line(c + Vector2(0, -13), c + Vector2(0, 2), col, 4.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -2), c + Vector2(7, -2), c + Vector2(0, 6)]), col)
		Icon.PATROL:
			# Two arrows chasing each other: back and forth.
			draw_arc(c, 11.0, PI * 0.1, PI * 0.9, 10, col, 3.0, true)
			draw_arc(c, 11.0, PI * 1.1, PI * 1.9, 10, accent, 3.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-14, 3), c + Vector2(-7, 3), c + Vector2(-11, -4)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(14, -3), c + Vector2(7, -3), c + Vector2(11, 4)]), accent)
		Icon.STRUCTURE:
			var f := get_theme_default_font()
			draw_rect(Rect2(c - Vector2(15, 13), Vector2(30, 26)), Color(0, 0, 0, 0.35))
			draw_rect(Rect2(c - Vector2(15, 13), Vector2(30, 26)), accent, false, 2.0)
			draw_string(f, c + Vector2(-15, 6), glyph, HORIZONTAL_ALIGNMENT_CENTER, 30, 16, col)
		Icon.UNIT:
			var font := get_theme_default_font()
			draw_circle(c, 15.0, Color(0, 0, 0, 0.35))
			draw_arc(c, 15.0, 0, TAU, 32, accent, 2.0, true)
			draw_string(font, c + Vector2(-15, 6), glyph, HORIZONTAL_ALIGNMENT_CENTER, 30, 17, col)
	var font := get_theme_default_font()
	var label: String = get_meta("label", "")
	draw_string(font, Vector2(0, size.y - 6), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, col)
	# Cost badge row along the bottom of the icon (cost_row.gd), red when short.
	if not cost.is_empty() or tip.has("supply") or int(tip.get("gives", 0)) > 0:
		var strip := Rect2(2, size.y - 31, size.x - 4, 14)
		draw_rect(strip.grow(1.0), Color(0, 0, 0, 0.6))
		CostRow.draw_row(self, strip, cost, _row_opt())
	ResBadges.draw_build_badges(self, tip, disabled)
	# Hero role and movement glyphs (hero summon buttons) sit under the tag.
	preload("hero_role_badge.gd").draw(self, Vector2(size.x - 18, 19), str(get_meta("role", "")), 13.0)
	preload("beginner/movement_glyph.gd").draw(self, Vector2(size.x - 34, 19), str(get_meta("movement", "")))
	if active or get_meta("gold", false):
		draw_rect(Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3), Color("ffd34a"), false, 3.0)
	if get_meta("new", false):
		draw_rect(Rect2(size.x - 30, size.y - 46, 28, 13), Color(0.55, 0.38, 0.0, 0.95))
		draw_string(font, Vector2(size.x - 30, size.y - 36), "NEW", HORIZONTAL_ALIGNMENT_CENTER, 28, 10, Color.WHITE)
	if not hotkey.is_empty():
		var w := hotkey_width()
		draw_rect(Rect2(3, 3, w, 15), Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(3, 15), hotkey, HORIZONTAL_ALIGNMENT_CENTER, w, 12, accent)
	# What the button is for, on the icon art's top-right corner
	# (card_tags.gd), always shown, never over the hotkey.
	CardTags.draw(self, str(get_meta("tag", "")), icon_rect(), _key_end(), disabled)


## Width of the hotkey badge at the top-left (0 without a key).
func hotkey_width() -> float:
	if hotkey.is_empty():
		return 0.0
	return maxf(15.0, get_theme_default_font().get_string_size(hotkey, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6.0)


## The icon art's square (generated art is drawn here; the tag sits in it).
func icon_rect() -> Rect2:
	var side := minf(size.x - 10.0, size.y - 18.0)
	return Rect2(Vector2((size.x - side) / 2.0, 3.0), Vector2(side, side))


func _key_end() -> float:
	return 3.0 + hotkey_width() if not hotkey.is_empty() else 0.0


## Where the tag pill is drawn, in local coordinates (empty without a tag).
func tag_rect() -> Rect2:
	var t := str(get_meta("tag", ""))
	return Rect2() if t.is_empty() else CardTags.pill_rect(t, icon_rect(), _key_end())


## Icon id for this slot: the unit/building/mutation/ability it names, else the order itself.
func _icon_texture() -> Texture2D:
	var id := arg if action in ["train", "build", "mutate", "building_mutate", "learn", "base_upgrade"] else action
	if id.is_empty() or not IconLibrary.has_icon(id):
		return null
	var state := "disabled" if disabled else ("pressed" if get_draw_mode() == DRAW_PRESSED
		else ("hover" if is_hovered() else "normal"))
	return IconLibrary.icon_sized(id, "", state, int(minf(size.x - 10.0, size.y - 18.0)))


func set_cost(c: Dictionary, player_resources: Dictionary) -> void:
	cost = c
	have = player_resources


func _row_opt() -> Dictionary:
	var o := Tooltip.row_opt(tip, 14)
	o["font"] = 12
	o["have"] = have
	o["time"] = 0.0
	o["dim"] = disabled and not o["supply_short"] and not str(tip.get("why", "")).begins_with("Not enough")
	if action != "train" and int(tip.get("supply", 0)) == 0:
		o.erase("supply")
	return o


func plain_tip() -> String:
	return Tooltip.plain(tip) if not tip.is_empty() else ""


func _make_custom_tooltip(for_text: String) -> Object:
	if tip.is_empty():
		return null
	var t := tip.duplicate()
	t["have"] = have
	return Tooltip.build(t)
