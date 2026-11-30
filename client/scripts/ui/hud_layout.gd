## WC3 bottom HUD sizing, in one place: minimap, centre info and command card
## are three frames in %BottomBar (an HBox anchored to the bottom) that share
## one height derived from the viewport, so their top and bottom edges line
## up. The minimap is a square filling its frame, the card a 4x3 grid of
## square buttons filling its frame, and the centre frame takes what is left
## between them, capped at CENTRE_MAX of the width and centred by two
## expanding gaps (it never stretches across the screen).
extends RefCounted

## Bar height as a share of the viewport height (0.277: 249 of 900 px, under
## the 250 px cap; the centre panel fits the unit block, a group's portrait
## row and one row of large spell buttons without clipping).
const HEIGHT_SHARE := 0.277
## Outer margin to the screen edges and the minimum gap between frames.
const MARGIN := 8.0
const GAP := 8.0
const CENTRE_MAX := 0.45
const CARD_COLS := 4
const CARD_ROWS := 3
const CARD_SEP := 6.0
## Map buttons column (fog-of-war eye) beside the minimap, plus its gap.
const MINIMAP_SIDE := 30.0


## Pure maths so tests can check it without a scene: frame sizes for a
## viewport and the frame's stylebox padding (left+right, top+bottom).
static func metrics(vp: Vector2, pad: Vector2) -> Dictionary:
	var h := roundf(vp.y * HEIGHT_SHARE)
	var inner := h - pad.y
	var button := floorf((inner - CARD_SEP * (CARD_ROWS - 1)) / CARD_ROWS)
	var card_w := button * CARD_COLS + CARD_SEP * (CARD_COLS - 1) + pad.x
	var map_w := inner + MINIMAP_SIDE + pad.x
	var free := vp.x - 2.0 * MARGIN - map_w - card_w - 2.0 * GAP
	return {"height": h, "inner": inner, "button": button, "card_w": card_w, "map_w": map_w,
		"centre_w": maxf(0.0, minf(vp.x * CENTRE_MAX, free))}


## Sizes %BottomBar and its frames; hud.gd calls it on ready and on resize.
static func apply(hud: Node) -> void:
	var bar: HBoxContainer = hud.get_node("%BottomBar")
	var vp := bar.get_viewport_rect().size
	var map_frame: PanelContainer = hud.get_node("%MinimapFrame")
	var sb := map_frame.get_theme_stylebox("panel")
	var m := metrics(vp, sb.get_minimum_size() if sb != null else Vector2.ZERO)
	bar.offset_left = MARGIN
	bar.offset_right = -MARGIN
	bar.offset_bottom = -MARGIN
	bar.offset_top = -MARGIN - m["height"]
	var inner: float = m["inner"]
	var minimap: Control = hud.get_node("%Minimap")
	minimap.custom_minimum_size = Vector2(inner, inner)
	map_frame.custom_minimum_size = Vector2(m["map_w"], m["height"])
	var card_frame: PanelContainer = hud.get_node("%CardFrame")
	card_frame.custom_minimum_size = Vector2(m["card_w"], m["height"])
	var card: GridContainer = hud.get_node("%CommandCard")
	card.add_theme_constant_override("h_separation", int(CARD_SEP))
	card.add_theme_constant_override("v_separation", int(CARD_SEP))
	for b in card.get_children():
		if b is Control:
			b.custom_minimum_size = Vector2(m["button"], m["button"])
	var centre: PanelContainer = hud.get_node("%SelectionFrame")
	centre.custom_minimum_size = Vector2(m["centre_w"], m["height"])
	# Portrait fills the centre frame's height; the info column takes the rest.
	var panel = hud.get_node("%SelectionPanel")
	if panel.has_method("fit_height"):
		panel.fit_height(inner)
	for f: Control in [map_frame, centre, card_frame]:
		f.size_flags_vertical = Control.SIZE_FILL
	for gap in ["LeftGap", "RightGap"]:
		(bar.get_node(gap) as Control).custom_minimum_size.x = GAP
