## Movement-type glyph beside a hero's role badge on the summon page: a
## wing for flyers (data "movement": "air"), a mole's dig mound for
## burrowers (the burrow tag); nothing for walkers.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")

const SKY := Color("9ad0e8")
const EARTH := Color("b08a5a")
const INK := Color(0.05, 0.03, 0.02, 0.9)


## "air", "burrow" or "" for unit `d`.
static func kind_of(d: GameData.UnitDef) -> String:
	if d == null:
		return ""
	if d.air:
		return "air"
	return "burrow" if d.has_tag(GameData.TAG_BURROW) else ""


static func tip_text(kind: String) -> String:
	return {"air": "Flies: crosses cliffs and water, only anti-air can hit it",
		"burrow": "Burrows: hides underground"}.get(kind, "")


## Draws the glyph in the square at `at` with side `side`.
static func draw(ci: CanvasItem, at: Vector2, kind: String, side := 13.0) -> void:
	if kind.is_empty():
		return
	var r := Rect2(at, Vector2(side, side))
	ci.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.65))
	var c := r.get_center()
	var s := side / 2.0
	if kind == "air":
		var wing := PackedVector2Array([c + Vector2(-s, s * 0.6), c + Vector2(-s * 0.2, -s * 0.8),
			c + Vector2(s, -s * 0.9), c + Vector2(s * 0.4, -s * 0.1), c + Vector2(s * 0.8, s * 0.1),
			c + Vector2(0, s * 0.5)])
		ci.draw_colored_polygon(wing, SKY)
		ci.draw_polyline(wing + PackedVector2Array([wing[0]]), INK, 1.0, true)
	else:
		ci.draw_arc(c + Vector2(0, s * 0.6), s * 0.9, PI, TAU, 10, EARTH, s * 0.55)
		ci.draw_circle(c + Vector2(s * 0.1, -s * 0.15), s * 0.3, Color("6a5a4a"))
