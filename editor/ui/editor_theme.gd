## The editor's look, built in code so it lives in one reviewable place.
## Dark neutral panels, one warm accent (amber, the colony colour), compact
## spacing like desktop tools, and clear focus/hover states.
extends RefCounted

const BG := Color("#1b1d21")          # window background
const PANEL := Color("#23262b")       # docks
const PANEL_2 := Color("#2b2f35")     # inputs, headers
const PANEL_3 := Color("#343941")     # hover
const BORDER := Color("#3a3f47")
const ETheme_BORDER_DIM := Color("#30343b")
const TEXT := Color("#d9dce1")
const TEXT_DIM := Color("#8c939d")
const ACCENT := Color("#e3a33b")
const ACCENT_DIM := Color("#9c6d22")
const OK := Color("#69b36b")
const ERROR := Color("#e0605a")
const WARN := Color("#d9b24a")
const INFO := Color("#5fa3d9")
const PLAYER_COLORS: Array[Color] = [Color("#d9463b"), Color("#3b7fd9"), Color("#3bb35a"), Color("#d9a83b"),
	Color("#9b5bd9"), Color("#3bc4c4"), Color("#d96bb0"), Color("#8a8a8a")]
const NEUTRAL_COLOR := Color("#a8977c")

const FONT_SIZE := 14
const SMALL := 12


static func player_color(owner: int) -> Color:
	return NEUTRAL_COLOR if owner < 0 else PLAYER_COLORS[owner % PLAYER_COLORS.size()]


static func box(bg: Color, radius: int = 4, border: Color = Color.TRANSPARENT, border_w: int = 0,
		pad_h: int = 8, pad_v: int = 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border_w > 0:
		s.border_color = border
		s.set_border_width_all(border_w)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_SIZE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Inter", "Noto Sans", "Cantarell", "DejaVu Sans", "sans-serif"])
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	font.hinting = TextServer.HINTING_LIGHT
	t.default_font = font

	for c in ["Label", "Button", "CheckBox", "CheckButton", "OptionButton", "MenuButton", "LineEdit", "TextEdit",
			"ItemList", "Tree", "TabBar", "TabContainer", "PopupMenu", "MenuBar", "SpinBox", "TooltipLabel", "LinkButton",
			"GraphNode", "GraphEdit", "RichTextLabel"]:
		t.set_color("font_color", c, TEXT)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)

	# Panels
	t.set_stylebox("panel", "Panel", box(PANEL, 0, BORDER, 0, 0, 0))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 0, BORDER, 0, 8, 8))
	t.set_stylebox("panel", "TooltipPanel", box(Color("#121316"), 4, BORDER, 1, 9, 6))
	t.set_stylebox("panel", "PopupPanel", box(PANEL_2, 4, BORDER, 1, 4, 4))
	t.set_stylebox("panel", "PopupMenu", box(PANEL_2, 4, BORDER, 1, 4, 4))
	t.set_stylebox("hover", "PopupMenu", box(ACCENT_DIM, 3, Color.TRANSPARENT, 0, 6, 3))
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", TEXT_DIM)
	t.set_color("font_accelerator_color", "PopupMenu", TEXT_DIM)
	t.set_constant("v_separation", "PopupMenu", 7)
	t.set_stylebox("panel", "AcceptDialog", box(PANEL, 6, BORDER, 1, 12, 12))
	# Embedded windows draw their title bar inside the border's top expand margin.
	var win := box(PANEL, 6, BORDER, 1, 0, 0)
	win.expand_margin_top = 32
	win.expand_margin_left = 8
	win.expand_margin_right = 8
	win.expand_margin_bottom = 8
	win.shadow_color = Color(0, 0, 0, 0.45)
	win.shadow_size = 14
	t.set_stylebox("embedded_border", "Window", win)
	var win_unfocused := win.duplicate()
	win_unfocused.border_color = ETheme_BORDER_DIM
	t.set_stylebox("embedded_unfocused_border", "Window", win_unfocused)
	t.set_font_size("title_font_size", "Window", 14)
	t.set_icon("close", "Window", Icons.get_icon("close", 14, TEXT_DIM))
	t.set_icon("close_pressed", "Window", Icons.get_icon("close", 14, Color.WHITE))
	t.set_color("title_color", "Window", TEXT)

	# Buttons
	var normal := box(PANEL_2, 4, BORDER, 1, 10, 5)
	var hover := box(PANEL_3, 4, Color("#4a515b"), 1, 10, 5)
	var pressed := box(ACCENT_DIM, 4, ACCENT, 1, 10, 5)
	var disabled := box(Color("#25282d"), 4, Color("#2e3238"), 1, 10, 5)
	var focus := box(Color.TRANSPARENT, 4, ACCENT, 1, 10, 5)
	for c in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", c, normal)
		t.set_stylebox("hover", c, hover)
		t.set_stylebox("pressed", c, pressed)
		t.set_stylebox("hover_pressed", c, pressed)
		t.set_stylebox("disabled", c, disabled)
		t.set_stylebox("focus", c, focus)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, Color.WHITE)
		t.set_color("font_disabled_color", c, Color("#5c636c"))
		t.set_color("icon_normal_color", c, TEXT)
		t.set_color("icon_disabled_color", c, Color("#5c636c"))
		t.set_constant("h_separation", c, 6)
	t.set_stylebox("normal", "MenuBar", box(Color.TRANSPARENT, 3, Color.TRANSPARENT, 0, 10, 4))
	t.set_stylebox("hover", "MenuBar", box(PANEL_3, 3, Color.TRANSPARENT, 0, 10, 4))
	t.set_stylebox("pressed", "MenuBar", box(ACCENT_DIM, 3, Color.TRANSPARENT, 0, 10, 4))
	t.set_stylebox("hover_pressed", "MenuBar", box(ACCENT_DIM, 3, Color.TRANSPARENT, 0, 10, 4))
	t.set_color("font_hover_color", "MenuBar", Color.WHITE)
	for c in ["CheckBox", "CheckButton"]:
		var flat := box(Color.TRANSPARENT, 4, Color.TRANSPARENT, 0, 4, 3)
		for s in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
			t.set_stylebox(s, c, flat)
		t.set_stylebox("focus", c, box(Color.TRANSPARENT, 4, ACCENT_DIM, 1, 4, 3))
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, TEXT)

	# Inputs
	var field := box(Color("#17191c"), 4, BORDER, 1, 8, 5)
	var field_focus := box(Color("#17191c"), 4, ACCENT, 1, 8, 5)
	for c in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", c, field)
		t.set_stylebox("focus", c, field_focus)
		t.set_stylebox("read_only", c, box(Color("#1f2125"), 4, Color("#2e3238"), 1, 8, 5))
		t.set_color("caret_color", c, ACCENT)
		t.set_color("selection_color", c, Color(ACCENT, 0.35))
		t.set_color("font_placeholder_color", c, Color("#5f6670"))
		t.set_color("font_uneditable_color", c, TEXT_DIM)
	# Trees and lists
	var list_bg := box(Color("#1d1f23"), 4, BORDER, 1, 4, 4)
	for c in ["Tree", "ItemList"]:
		t.set_stylebox("panel", c, list_bg)
		t.set_stylebox("focus", c, box(Color.TRANSPARENT, 4, ACCENT_DIM, 1, 4, 4))
		t.set_stylebox("selected", c, box(Color(ACCENT, 0.28), 3, Color.TRANSPARENT, 0, 2, 2))
		t.set_stylebox("selected_focus", c, box(Color(ACCENT, 0.36), 3, Color.TRANSPARENT, 0, 2, 2))
		t.set_stylebox("hovered", c, box(Color(1, 1, 1, 0.05), 3, Color.TRANSPARENT, 0, 2, 2))
		t.set_stylebox("cursor", c, box(Color.TRANSPARENT, 3, ACCENT_DIM, 1, 2, 2))
		t.set_stylebox("cursor_unfocused", c, box(Color.TRANSPARENT, 3, Color.TRANSPARENT, 0, 2, 2))
		t.set_color("font_selected_color", c, Color.WHITE)
		t.set_color("font_hovered_color", c, Color.WHITE)
		t.set_color("guide_color", c, Color(1, 1, 1, 0.04))
	t.set_constant("v_separation", "ItemList", 4)
	t.set_constant("h_separation", "ItemList", 6)
	t.set_constant("item_margin", "Tree", 12)
	t.set_constant("v_separation", "Tree", 4)
	t.set_constant("draw_guides", "Tree", 1)
	t.set_stylebox("title_button_normal", "Tree", box(PANEL_2, 0, BORDER, 0, 8, 5))
	t.set_stylebox("title_button_hover", "Tree", box(PANEL_3, 0, BORDER, 0, 8, 5))
	t.set_stylebox("title_button_pressed", "Tree", box(ACCENT_DIM, 0, BORDER, 0, 8, 5))
	t.set_color("title_button_color", "Tree", TEXT_DIM)
	t.set_font_size("title_button_font_size", "Tree", SMALL)
	t.set_color("children_hl_line_color", "Tree", BORDER)
	t.set_color("parent_hl_line_color", "Tree", BORDER)

	# Tabs
	var tab_sel := box(PANEL, 0, ACCENT, 0, 14, 7)
	tab_sel.border_width_top = 2
	tab_sel.border_color = ACCENT
	var tab_unsel := box(Color("#1f2125"), 0, BORDER, 0, 14, 7)
	var tab_hover := box(PANEL_2, 0, BORDER, 0, 14, 7)
	for c in ["TabBar", "TabContainer"]:
		t.set_stylebox("tab_selected", c, tab_sel)
		t.set_stylebox("tab_unselected", c, tab_unsel)
		t.set_stylebox("tab_hovered", c, tab_hover)
		t.set_stylebox("tab_focus", c, box(Color.TRANSPARENT, 0, ACCENT_DIM, 1, 14, 7))
		t.set_stylebox("tab_disabled", c, tab_unsel)
		t.set_color("font_selected_color", c, Color.WHITE)
		t.set_color("font_unselected_color", c, TEXT_DIM)
		t.set_color("font_hovered_color", c, TEXT)
	t.set_stylebox("panel", "TabContainer", box(PANEL, 0, BORDER, 0, 8, 8))
	t.set_stylebox("tabbar_background", "TabContainer", box(Color("#1f2125"), 0, BORDER, 0, 0, 0))

	# Sliders, scrollbars, separators
	t.set_stylebox("slider", "HSlider", box(Color("#17191c"), 3, BORDER, 1, 0, 2))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT_DIM, 3, Color.TRANSPARENT, 0, 0, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, 3, Color.TRANSPARENT, 0, 0, 2))
	t.set_icon("grabber", "HSlider", Icons.dot(14, ACCENT.lightened(0.2)))
	t.set_icon("grabber_highlight", "HSlider", Icons.dot(14, Color.WHITE))
	for c in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", c, box(Color(0, 0, 0, 0.0), 4, Color.TRANSPARENT, 0, 3, 3))
		t.set_stylebox("grabber", c, box(Color("#4a505a"), 4, Color.TRANSPARENT, 0, 3, 3))
		t.set_stylebox("grabber_highlight", c, box(Color("#5d646f"), 4, Color.TRANSPARENT, 0, 3, 3))
		t.set_stylebox("grabber_pressed", c, box(ACCENT_DIM, 4, Color.TRANSPARENT, 0, 3, 3))
	var sep := StyleBoxLine.new()
	sep.color = BORDER
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = BORDER
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)
	t.set_constant("separation", "HSeparator", 8)
	t.set_constant("separation", "VSeparator", 8)
	t.set_constant("separation", "HBoxContainer", 6)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("h_separation", "GridContainer", 8)
	t.set_constant("v_separation", "GridContainer", 6)
	t.set_constant("separation", "HSplitContainer", 1)
	t.set_constant("separation", "VSplitContainer", 1)
	t.set_icon("grabber", "HSplitContainer", ImageTexture.new())
	t.set_icon("grabber", "VSplitContainer", ImageTexture.new())

	# Graph editor
	t.set_stylebox("panel", "GraphEdit", box(Color("#18191c"), 0, BORDER, 0, 0, 0))
	t.set_color("grid_major", "GraphEdit", Color(1, 1, 1, 0.07))
	t.set_color("grid_minor", "GraphEdit", Color(1, 1, 1, 0.03))
	t.set_stylebox("panel", "GraphNode", box(Color("#2a2d33"), 0, BORDER, 1, 10, 6))
	t.set_stylebox("panel_selected", "GraphNode", box(Color("#2f333a"), 0, ACCENT, 2, 10, 6))
	t.set_stylebox("titlebar", "GraphNode", box(PANEL_3, 0, BORDER, 1, 10, 5))
	t.set_stylebox("titlebar_selected", "GraphNode", box(ACCENT_DIM, 0, ACCENT, 2, 10, 5))
	t.set_constant("separation", "GraphNode", 4)
	t.set_constant("port_h_offset", "GraphNode", 0)
	t.set_color("title_color", "GraphNode", Color.WHITE)
	return t


const Icons = preload("icons.gd")
