## Resource badges on buildings and panels, all from res_glyphs.gd:
## drop-off buildings carry food + crystal glyphs ("drop-off for X"),
## supply buildings a gold supply glyph with "+N", build buttons a small
## role-coloured tag. Also the tiny hooks other panels call in place of a
## line they already had (selection panel name icon, construction site cost,
## lobby start resources), so those files do not grow.
extends RefCounted

const ResGlyphs = preload("res_glyphs.gd")
const CostRow = preload("cost_row.gd")

const ROLE_COLORS := {"base": Color("e8a33a"), "supply": ResGlyphs.SUPPLY, "economy": ResGlyphs.FOOD,
	"defense": Color("e8473a"), "utility": Color("b9a6e0"), "mutation": Color("d36fd8"),
	"upgrade": ResGlyphs.MINERALS}
const ROLE_TAGS := {"base": "BASE", "supply": "SUP", "economy": "ECO", "defense": "DEF",
	"utility": "UTL", "mutation": "MUT", "upgrade": "UPG"}
const DROPOFF_TEXT := "Drop-off for food and minerals"


## Tooltip rows under the cost: drop-off glyphs and the big "+N supply".
static func tooltip_badges(col: VBoxContainer, tip: Dictionary) -> void:
	if tip.get("dropoff", false):
		col.add_child(badge_row(["food", "minerals"], DROPOFF_TEXT, CostRow.INK, 20))
	if int(tip.get("gives", 0)) > 0:
		col.add_child(badge_row(["supply"], "+%d supply" % int(tip["gives"]), ResGlyphs.SUPPLY, 24))


static func badge_row(kinds: Array, text: String, color: Color, px: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for k: String in kinds:
		var g := ResGlyphs.make(k, px)
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(g)
	var l := Label.new()
	CostRow.style_label(l, color, px - 6)
	l.text = text
	row.add_child(l)
	return row


## Build button extras painted on the slot: role tag top-right, drop-off
## glyphs left under the hotkey. Reads the slot's tip (build_menu.tip).
static func draw_build_badges(ci: Control, tip: Dictionary, dim: bool) -> void:
	var role := str(tip.get("role", ""))
	# The role glyph (building_roles.gd) in its colour; the text tag only
	# where no role key was given.
	# B menu: frame and tag in the category colour (Supply / Mutation / Base /
	# Hero, building_roles.gd), the role glyph left of the tag when it fits.
	if tip.has("category") and not str(tip["category"]).is_empty():
		var roles = preload("building_roles.gd")
		var cat := str(tip["category"])
		var col: Color = roles.category_color(cat) if not dim else Color("5e5140")
		ci.draw_rect(Rect2(Vector2.ONE, ci.size - Vector2(2, 2)), Color(col, 0.85), false, 2.0)
		var font := CostRow.bold_font()
		var w := font.get_string_size(cat, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 6.0
		var r := Rect2(ci.size.x - w - 3.0, 3.0, w, 12.0)
		ci.draw_rect(r, Color(0, 0, 0, 0.7))
		ci.draw_rect(r, col, false, 1.0)
		ci.draw_string(font, r.position + Vector2(3, 9.5), cat, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
		if r.position.x - 14.0 > 18.0:
			roles.draw(ci, Rect2(r.position.x - 13.0, 3.0, 11.0, 11.0), str(tip.get("role_key", "")), dim)
	elif ROLE_TAGS.has(role):
		var font := CostRow.bold_font()
		var text: String = ROLE_TAGS[role]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 6.0
		var r := Rect2(ci.size.x - w - 3.0, 3.0, w, 12.0)
		var c: Color = ROLE_COLORS[role] if not dim else Color("5e5140")
		ci.draw_rect(r, Color(0, 0, 0, 0.65))
		ci.draw_rect(r, c, false, 1.5)
		ci.draw_string(font, r.position + Vector2(3, 9.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, c)
	if tip.get("dropoff", false):
		var mode := "off" if dim else ""
		ResGlyphs.draw(ci, "food", Rect2(3, 20, 13, 13), mode)
		ResGlyphs.draw(ci, "minerals", Rect2(3, 33, 13, 13), mode)


## Selection panel, unit / other: hides the name glyph and the site cost.
static func hide(icon: Control) -> void:
	icon.visible = false
	_tag(icon).visible = false
	_site_row(icon).visible = false


## Selection panel, resource node: the node's glyph, big.
static func resource(icon: Control, kind: String) -> void:
	icon.kind = kind if kind in ["food", "minerals"] else "minerals"
	icon.custom_minimum_size = Vector2(28, 28)
	_site_row(icon).visible = false
	_tag(icon).visible = false


## Selection panel, building: supply glyph for supply buildings, food glyph
## for drop-offs, none otherwise; the cost row while it is a site.
static func building(icon: Control, d, constructing: bool) -> void:
	var cat: String = preload("building_roles.gd").category_of(d)
	var tag := _tag(icon)
	tag.text = cat
	tag.visible = not cat.is_empty()
	tag.add_theme_color_override("font_color", preload("building_roles.gd").category_color(cat))
	tag.tooltip_text = "%s building (B menu tab)  ·  role: %s" % [cat, d.role]
	icon.custom_minimum_size = Vector2(24, 24)
	icon.visible = d.supply > 0 or d.is_dropoff()
	icon.kind = "supply" if d.supply > 0 else "food"
	icon.tooltip_text = "+%d supply" % d.supply if d.supply > 0 else DROPOFF_TEXT
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := _site_row(icon)
	row.visible = constructing
	if constructing and row.get_meta("for", "") != d.id:
		row.set_meta("for", d.id)
		CostRow.fill(row, d.cost, {"px": 18, "font": 15, "gives": d.supply})


## The site cost row lives at the end of the name row, next to the name.
static func _site_row(icon: Control) -> HBoxContainer:
	var parent := icon.get_parent()
	var row: HBoxContainer = parent.get_node_or_null("SiteCost") if parent != null else null
	if row == null:
		row = CostRow.make({})
		row.name = "SiteCost"
		row.tooltip_text = "What this building costs"
		if parent != null:
			parent.add_child(row)
	return row


## Lobby: the start resources label gets the food and crystal glyphs.
static func lead(label: Label, option_id: String) -> Control:
	if option_id != "resources":
		return label
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.custom_minimum_size.x = label.custom_minimum_size.x
	label.custom_minimum_size.x = 0
	for k in ["food", "minerals"]:
		var g := ResGlyphs.make(k, 18)
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(g)
	row.add_child(label)
	row.tooltip_text = label.tooltip_text
	return row


## The category tag (Supply / Mutation / Base / Hero) right of a building's
## name in the selection panel, made on first use.
static func _tag(icon: Control) -> Label:
	var parent := icon.get_parent()
	var l: Label = parent.get_node_or_null("CategoryTag") if parent != null else null
	if l == null:
		l = Label.new()
		l.name = "CategoryTag"
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.add_theme_font_size_override("font_size", 12)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.6)
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		l.add_theme_stylebox_override("normal", sb)
		if parent != null:
			parent.add_child(l)
	return l
