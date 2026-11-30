## Resource badges on buildings and panels, all from res_glyphs.gd:
## drop-off buildings carry food + crystal glyphs ("drop-off for X"),
## supply buildings a gold supply glyph with "+N", build buttons a frame in
## the role colour (their text tag is card_tags.gd). Also the tiny hooks
## other panels call in place of a line they already had (selection panel name icon, construction site cost,
## lobby start resources), so those files do not grow.
extends RefCounted

const ResGlyphs = preload("res_glyphs.gd")
const CostRow = preload("cost_row.gd")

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


## Build button extras painted on the slot: role-colour frame, drop-off
## glyphs left under the hotkey. Reads the slot's tip (build_menu.tip).
static func draw_build_badges(ci: Control, tip: Dictionary, dim: bool) -> void:
	# The role tag itself is the pill card_tags.gd draws top-right (it
	# replaced the tiny glyph); here only the frame in the role colour.
	if tip.has("role_key") and not str(tip["role_key"]).is_empty():
		var frame: Color = preload("building_roles.gd").color(str(tip["role_key"])) if not dim else Color("5e5140")
		ci.draw_rect(Rect2(Vector2.ONE, ci.size - Vector2(2, 2)), Color(frame, 0.85), false, 2.0)
	if tip.get("dropoff", false):
		var mode := "off" if dim else ""
		ResGlyphs.draw(ci, "food", Rect2(3, 20, 13, 13), mode)
		ResGlyphs.draw(ci, "minerals", Rect2(3, 33, 13, 13), mode)


## Selection panel, unit / other: hides the name glyph and the site cost.
static func hide(icon: Control) -> void:
	icon.visible = false
	_site_row(icon).visible = false


## Selection panel, resource node: the node's glyph, big.
static func resource(icon: Control, kind: String) -> void:
	icon.kind = kind if kind in ["food", "minerals"] else "minerals"
	icon.custom_minimum_size = Vector2(28, 28)
	_site_row(icon).visible = false


## Selection panel, building: supply glyph for supply buildings, food glyph
## for drop-offs, none otherwise; the cost row while it is a site.
static func building(icon: Control, d, constructing: bool) -> void:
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
