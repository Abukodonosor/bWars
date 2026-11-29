## Hero role badge: a small coloured tag with a drawn glyph that says what a
## hero is for (data hero_role). One look for the hero house card, the hero
## avatar column, the portrait and the F12 legend:
##   eco coin-leaf green, tank shield, fighter sword, assassin dagger,
##   support cross, caster star, summoner egg, builder hammer.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const IconLibrary = preload("icon_library.gd")

const ROLES := {
	"eco": ["Eco", Color("4fbf4a")], "tank": ["Tank", Color("8a9bb0")], "fighter": ["Fighter", Color("d9503a")],
	"assassin": ["Assassin", Color("9a5ad6")], "support": ["Support", Color("e8e0c0")],
	"caster": ["Caster", Color("3f8cff")], "summoner": ["Summoner", Color("e8c63a")],
	"builder": ["Builder", Color("e0913a")],
}
const INK := Color(0.06, 0.04, 0.02)


static func role_of(data: GameData, hero_id: String) -> String:
	var h = data.heroes.get(hero_id) if data != null else null
	return str(h.role) if h != null else ""


static func label(role: String) -> String:
	return ROLES[role][0] if ROLES.has(role) else ""


static func legend() -> String:
	var parts: Array[String] = []
	for r: String in ROLES:
		parts.append("%s (%s)" % [ROLES[r][0], {"eco": "coin", "tank": "shield", "fighter": "sword",
			"assassin": "dagger", "support": "cross", "caster": "star", "summoner": "egg", "builder": "hammer"}[r]])
	return "Hero roles: " + ", ".join(parts)


## The tag: a rounded square in the role colour with its glyph, `side` px.
static func draw(ci: CanvasItem, at: Vector2, role: String, side := 14.0) -> void:
	if not ROLES.has(role):
		return
	var col: Color = ROLES[role][1]
	var r := Rect2(at, Vector2(side, side))
	ci.draw_rect(r, Color(0, 0, 0, 0.75))
	ci.draw_rect(r.grow(-1.0), col)
	var c := r.get_center()
	var s := side * 0.32
	match role:
		"eco":
			ci.draw_circle(c, s, Color("e8c63a"))
			ci.draw_line(c + Vector2(-s * 0.6, s * 0.6), c + Vector2(s * 0.7, -s * 0.7), Color("2f7a2a"), 1.5)
		"tank":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s, -s), c + Vector2(s, -s), c + Vector2(s, 0),
				c + Vector2(0, s * 1.2), c + Vector2(-s, 0)]), INK)
		"fighter":
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), INK, 2.0)
			ci.draw_line(c + Vector2(-s * 0.7, -s * 0.1), c + Vector2(-s * 0.1, s * 0.6), INK, 2.0)
		"assassin":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 1.2), c + Vector2(s * 0.35, s * 0.2),
				c + Vector2(0, s * 0.5), c + Vector2(-s * 0.35, s * 0.2)]), INK)
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.6), c + Vector2(s * 0.5, s * 0.6), INK, 1.5)
		"support":
			ci.draw_rect(Rect2(c - Vector2(s * 0.3, s), Vector2(s * 0.6, s * 2)), Color("2f9a3a"))
			ci.draw_rect(Rect2(c - Vector2(s, s * 0.3), Vector2(s * 2, s * 0.6)), Color("2f9a3a"))
		"caster":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(TAU * i / 10.0 - PI / 2) * (s * 1.1 if i % 2 == 0 else s * 0.45))
			ci.draw_colored_polygon(pts, Color(1, 1, 1, 0.95))
		"summoner":
			var egg := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0
				egg.append(c + Vector2(cos(a) * s * 0.75, sin(a) * s * (1.0 if sin(a) > 0 else 1.25)))
			ci.draw_colored_polygon(egg, Color(1, 0.97, 0.88))
		"builder":
			ci.draw_line(c + Vector2(-s * 0.2, -s * 0.4), c + Vector2(s * 0.6, s), INK, 2.0)
			ci.draw_rect(Rect2(c + Vector2(-s, -s), Vector2(s * 1.4, s * 0.6)), INK)


## Tooltip rows for a hero (tooltip.gd calls it when the tip has "role"):
## the badge with its name and role_text, then the three key ability icons.
static func tooltip_rows(col: Container, tip: Dictionary) -> void:
	var role := str(tip.get("role", ""))
	if ROLES.has(role):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var tag := Control.new()
		tag.custom_minimum_size = Vector2(16, 16)
		tag.draw.connect(func() -> void: draw(tag, Vector2.ZERO, role, 16.0))
		row.add_child(tag)
		var l := Label.new()
		l.text = "%s  ·  %s" % [label(role), str(tip.get("role_text", ""))]
		l.add_theme_color_override("font_color", ROLES[role][1].lightened(0.2))
		row.add_child(l)
		col.add_child(row)
	var icons: Array = tip.get("ability_icons", [])
	if icons.is_empty():
		return
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 4)
	for ab: String in icons:
		var t := TextureRect.new()
		t.custom_minimum_size = Vector2(26, 26)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.texture = IconLibrary.icon_sized(ab, "abilities", "normal", 26)
		strip.add_child(t)
	col.add_child(strip)
