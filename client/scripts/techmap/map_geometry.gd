## Turns a layout.gd grid into content-space geometry for the tech map:
## node rects, the lane band rects across the building columns, column
## title anchors and the total extent. Pure.
extends RefCounted

const Lanes = preload("lanes.gd")

const CELL := Vector2(190, 128)
const MARGIN := Vector2(40, 54)
## Room left of the building columns for the lane titles.
const BAND_PAD := 24.0


static func node_pos(grid: Vector2) -> Vector2:
	return MARGIN + grid * CELL


static func build(lay: Dictionary, node_size: Vector2) -> Dictionary:
	var rects := {}
	for id: String in lay["pos"]:
		rects[id] = Rect2(node_pos(lay["pos"][id]), node_size)
	var bc: Vector2i = lay["band_cols"]
	var x0 := node_pos(Vector2(bc.x, 0)).x - BAND_PAD
	var x1 := node_pos(Vector2(bc.y, 0)).x + node_size.x + BAND_PAD
	var gap_y := CELL.y - node_size.y
	var bands: Array = []
	for b: Dictionary in lay["bands"]:
		var y0 := node_pos(Vector2(0, b["row0"])).y - gap_y / 2.0 + 2.0
		var h := float(b["rows"]) * CELL.y - 4.0
		bands.append({"rect": Rect2(x0, y0, x1 - x0, h), "title": b["title"],
			"short": Lanes.SHORT.get(b["lane"], b["title"]),
			"color": Lanes.COLORS.get(b["lane"], Lanes.COLORS["utility"])})
	var titles: Array = []
	for c: int in lay["titles"]:
		var x := node_pos(Vector2(c, 0)).x + node_size.x / 2.0 - 90.0
		titles.append({"at": Vector2(x, MARGIN.y - 22.0), "text": lay["titles"][c]})
	var extent := MARGIN * 2 + Vector2(lay["cols"], lay["rows"]) * CELL
	return {"rects": rects, "bands": bands, "titles": titles, "extent": extent}
