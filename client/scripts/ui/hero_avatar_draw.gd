## Drawing of one WC3 hero avatar in the left-edge column (hero_panel.gd,
## compact mode): the hero's rendered portrait (portrait_cache.gd) in a
## golden ring with the team colour behind, F-key top-left, class diamond
## top-right, level bottom-right, a pulsing gold "+" while skill points
## wait, a revive countdown over a darkened portrait, HP and mana below.
extends RefCounted

const Badge = preload("unit_class_badge.gd")
const GOLD := Color("ffcf5a")


static func draw(card: Control, info: Dictionary, tex: Texture2D) -> void:
	var font := card.get_theme_default_font()
	var dead: bool = info["dead"]
	var team: Color = info["color"]
	var side := card.size.x
	var box := Rect2(Vector2.ZERO, Vector2(side, side))
	var c := box.get_center()
	card.draw_rect(box, Color(0.07, 0.05, 0.03, 0.9))
	card.draw_circle(c, side * 0.44, team.darkened(0.6) if not dead else Color(0.2, 0.2, 0.2))
	if tex != null:
		card.draw_texture_rect(tex, box.grow(-3), false, Color(0.45, 0.45, 0.45) if dead else Color.WHITE)
	else:
		card.draw_string(font, c + Vector2(-side / 2.0, 7), info["initials"], HORIZONTAL_ALIGNMENT_CENTER, side, 20,
			Color("f2dcae") if not dead else Color(0.6, 0.6, 0.6))
	var gold := GOLD if not dead else Color(0.45, 0.45, 0.45)
	if info["selected"]:
		gold = gold.lightened(0.3)
	var flash: float = card.get("_flash")
	if flash > 0.0:
		gold = gold.lerp(Color.WHITE, flash)
	card.draw_rect(box.grow(-1), gold, false, 2.0 + flash * 2.0 + (1.0 if info["selected"] else 0.0))
	card.draw_rect(Rect2(1, 1, 20, 14), Color(0, 0, 0, 0.6))
	card.draw_string(font, Vector2(1, 12), "F%d" % (card.get("index") + 1), HORIZONTAL_ALIGNMENT_CENTER, 20, 10,
		Color("e8a33a"))
	Badge.draw(card, box, info.get("class", ""), 4.5, 3.0)
	preload("hero_role_badge.gd").draw(card, Vector2(2, side - 16), str(info.get("role", "")), 14.0)
	var lv := Vector2(side - 11, side - 11)
	card.draw_circle(lv, 10.0, Color("2a1a08"))
	card.draw_arc(lv, 10.0, 0, TAU, 20, Color("e8a33a"), 1.5, true)
	card.draw_string(font, lv + Vector2(-10, 5), str(info["level"]), HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("ffd34a"))
	if info["points"] > 0 and not dead:
		var pulse := 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() / 260.0))
		var pc := Vector2(11, side - 11)
		card.draw_circle(pc, 9.0 + pulse, Color(0.55, 0.38, 0.0, pulse))
		card.draw_string(font, pc + Vector2(-9, 6), "+", HORIZONTAL_ALIGNMENT_CENTER, 18, 17, Color("ffe68a"))
	var y := side + 4
	if dead:
		var reviving: bool = info["revive_frac"] >= 0.0
		if reviving:
			card.draw_rect(box.grow(-3), Color(0, 0, 0, 0.45))
			card.draw_string(font, c + Vector2(-side / 2.0, 8), "%ds" % info.get("revive_secs", 0),
				HORIZONTAL_ALIGNMENT_CENTER, side, 20, Color("ffd34a"))
			_bar(card, Rect2(2, y, side - 4, 6), info["revive_frac"], Color("e8a33a"))
		card.draw_string(font, Vector2(0, y + 18), "Reviving" if reviving else "Revive", HORIZONTAL_ALIGNMENT_CENTER,
			side, 11, Color("e8473a"))
		return
	_bar(card, Rect2(2, y, side - 4, 6), info["hp_frac"], Color("4fd64a"))
	_bar(card, Rect2(2, y + 9, side - 4, 6), info["mana_frac"], Color("4a8cff"))


static func _bar(card: Control, r: Rect2, frac: float, color: Color) -> void:
	card.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.8))
	card.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), color)
