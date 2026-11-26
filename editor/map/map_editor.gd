## Map editor module: tool palette (left), 3D view (centre), minimap,
## inspector and history (right). Palettes are generated from data/, so new
## units, buildings and tunnel types show up without editor changes.
extends HSplitContainer

signal status(text: String)
signal hover(text: String)
signal title_changed

const MapDocument = preload("map_document.gd")
const MapView = preload("map_view.gd")
const Minimap = preload("minimap.gd")
const MapData = preload("res://sim/map_data.gd")
const W = preload("res://editor/ui/widgets.gd")
const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const Paths = preload("res://editor/core/paths.gd")

const DOODADS := [
	["pebble", "Pebble", true], ["acorn", "Acorn", true], ["mushroom", "Mushroom", false],
	["grass_tuft", "Grass tuft", false], ["clover", "Clover", false], ["twig", "Twig", false], ["dry_leaf", "Dry leaf", false],
]
const CATEGORIES := [
	["units", "unit", "Units (U)"], ["buildings", "building", "Buildings (B)"], ["resources", "resource", "Resources (R)"],
	["camps", "camp", "Creep camps (C)"], ["creeps", "unit", "Neutral creeps (N)"], ["mercs", "building", "Mercenary camps (M)"],
	["structures", "building", "Neutral structures (X)"],
	["tunnels", "tunnel", "Tunnels (T)"], ["doodads", "doodad", "Doodads (E)"],
	["starts", "start", "Start locations"], ["regions", "region", "Regions"],
]
## Camp difficulty -> minimap level (WC3 green/orange/red; bosses share red) and
## default guard / leash radii (docs/NEUTRALS.md, sim/neutral.gd).
const CAMP_DIFFICULTY := {
	"easy": {"level": 1, "guard": 6.0, "leash": 14.0}, "medium": {"level": 2, "guard": 7.0, "leash": 16.0},
	"hard": {"level": 3, "guard": 8.0, "leash": 18.0}, "boss": {"level": 3, "guard": 9.0, "leash": 20.0},
}
const BRUSHES := [
	[MapDocument.Brush.RAISE, "raise", "Raise", "1"], [MapDocument.Brush.LOWER, "lower", "Lower", "2"],
	[MapDocument.Brush.SMOOTH, "smooth", "Smooth", "3"], [MapDocument.Brush.FLATTEN, "flatten", "Flatten (plateau)", "4"],
	[MapDocument.Brush.NOISE, "noise", "Roughen", "5"], [MapDocument.Brush.PAINT, "paint", "Paint terrain", "6"],
]

var doc := MapDocument.new()
var repo
var view: MapView
var minimap: Minimap

var _tabs: TabContainer
var _brush_buttons: Dictionary = {}
var _select_button: Button
var _size_slider: HSlider
var _strength_slider: HSlider
var _terrain_list: ItemList
var _category := "units"
var _category_buttons: Dictionary = {}
var _palette: ItemList
var _palette_specs: Array[Dictionary] = []
var _owner_pick: OptionButton
var _faction_pick: OptionButton
var _search: LineEdit
var _owner_row: Control
var _faction_row: Control
var _inspector: VBoxContainer
var _history_list: ItemList
var _problems: ItemList
var _meta_fields: Dictionary = {}
var _rebuilding_inspector := false


func setup(data_repo) -> void:
	repo = data_repo


func _ready() -> void:
	add_theme_constant_override("separation", 1)
	_build_left()
	var center_right := HSplitContainer.new()
	center_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(center_right)
	view = MapView.new()
	view.repo = repo
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.custom_minimum_size = Vector2(400, 300)
	center_right.add_child(view)
	_build_right(center_right)
	view.set_document(doc)
	view.status.connect(func(t: String) -> void: status.emit(t))
	view.hover_changed.connect(_on_hover)
	view.tool_finished.connect(_on_tool_finished)
	doc.selection_changed.connect(_rebuild_inspector)
	doc.map_changed.connect(_on_map_changed)
	doc.map_replaced.connect(_on_map_replaced)
	doc.history.changed.connect(_refresh_history)
	minimap.view_rect = view.camera_ground_rect
	minimap.jump.connect(view.focus_on)
	_on_map_replaced()
	_select_brush(MapDocument.Brush.RAISE)
	_set_select_tool()


# --- Left dock ---

func _build_left() -> void:
	var dock := W.dock(300)
	dock.add_theme_stylebox_override("panel", ETheme.box(ETheme.PANEL, 0, ETheme.BORDER, 0, 0, 0))
	add_child(dock)
	_tabs = TabContainer.new()
	_tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(_tabs)
	_tabs.add_child(_build_terrain_tab())
	_tabs.add_child(_build_objects_tab())
	_tabs.add_child(_build_map_tab())
	_tabs.set_tab_icon(0, Icons.get_icon("raise", 16))
	_tabs.set_tab_icon(1, Icons.get_icon("unit", 16))
	_tabs.set_tab_icon(2, Icons.get_icon("map", 16))
	_tabs.tab_changed.connect(func(i: int) -> void:
		view.show_regions = i == 1 and _category == "regions"
		if i == 0:
			_select_brush(view.brush)
		elif i == 1:
			_set_select_tool()
		else:
			_validate())


func _scroll_page(page_name: String) -> Array:
	var scroll := ScrollContainer.new()
	scroll.name = page_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)
	return [scroll, v]


func _build_terrain_tab() -> Control:
	var page := _scroll_page("Terrain")
	var v: VBoxContainer = page[1]
	var tools := W.section(v, "Tools")
	var grid := GridContainer.new()
	grid.columns = 3
	tools.add_child(grid)
	var group := ButtonGroup.new()
	for b: Array in BRUSHES:
		var btn := W.icon_button(b[1], "%s  [%s]" % [b[2], b[3]], true, b[2].split(" ")[0])
		btn.button_group = group
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_select_brush.bind(b[0]))
		grid.add_child(btn)
		_brush_buttons[b[0]] = btn
	var brush := W.section(v, "Brush")
	_size_slider = W.slider(brush, "Size", 0.5, 30.0, 0.5, view_brush_radius(),
		func(x: float) -> String: return String.num(x, 1), "Brush radius in world units  [ and ]  or Ctrl+wheel")
	_size_slider.value_changed.connect(func(x: float) -> void: view.brush_radius = x)
	_strength_slider = W.slider(brush, "Strength", 0.05, 1.0, 0.05, 0.5,
		func(x: float) -> String: return "%d%%" % roundi(x * 100), "How fast the brush works  Shift+wheel")
	_strength_slider.value_changed.connect(func(x: float) -> void: view.brush_strength = x)
	var types := W.section(v, "Terrain types")
	_terrain_list = ItemList.new()
	_terrain_list.auto_height = true
	_terrain_list.fixed_icon_size = Vector2i(18, 18)
	_terrain_list.tooltip_text = "Pick a terrain to paint with. Pathing and digging rules show in each tooltip."
	_terrain_list.item_selected.connect(func(i: int) -> void:
		view.paint_index = i
		_select_brush(MapDocument.Brush.PAINT))
	types.add_child(_terrain_list)
	var display := W.section(v, "Display")
	var grid_toggle := CheckBox.new()
	grid_toggle.text = "Show cell grid  (G)"
	grid_toggle.toggled.connect(func(on: bool) -> void: view.show_grid = on)
	display.add_child(grid_toggle)
	_meta_fields["grid_toggle"] = grid_toggle
	display.add_child(W.dim_label("Hold the left mouse button to sculpt. Middle-drag pans, wheel zooms, WASD moves the camera."))
	return page[0]


func view_brush_radius() -> float:
	return 6.0


func _build_objects_tab() -> Control:
	var page := _scroll_page("Objects")
	var v: VBoxContainer = page[1]
	var cats := W.section(v, "Palette")
	var grid := GridContainer.new()
	grid.columns = 4
	cats.add_child(grid)
	var group := ButtonGroup.new()
	for c: Array in CATEGORIES:
		var b := W.icon_button(c[1], c[2], true)
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_category.bind(c[0]))
		grid.add_child(b)
		_category_buttons[c[0]] = b
	_owner_pick = W.option(["Neutral"])
	_owner_pick.tooltip_text = "Who owns placed units and buildings. Creeps are always neutral."
	_owner_pick.item_selected.connect(func(_i: int) -> void: _refresh_palette())
	_owner_row = W.row(cats, "Owner", _owner_pick, "", 64)
	_faction_pick = W.option(["All factions"])
	_faction_pick.item_selected.connect(func(_i: int) -> void: _refresh_palette())
	_faction_row = W.row(cats, "Faction", _faction_pick, "Filter the palette by faction", 64)
	_search = LineEdit.new()
	_search.placeholder_text = "Search palette…"
	_search.right_icon = Icons.get_icon("search", 16, ETheme.TEXT_DIM)
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _refresh_palette())
	cats.add_child(_search)
	_palette = ItemList.new()
	_palette.custom_minimum_size.y = 330
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette.fixed_icon_size = Vector2i(18, 18)
	_palette.item_selected.connect(_on_palette_pick)
	_palette.item_activated.connect(_on_palette_pick)
	cats.add_child(_palette)
	cats.add_child(W.dim_label("Click an entry, then click the map. Shift+click places several. Right-click or Esc stops."))
	return page[0]


func _build_map_tab() -> Control:
	var page := _scroll_page("Map")
	var v: VBoxContainer = page[1]
	var info := W.section(v, "Map properties")
	for f: Array in [["name", "Name", "Shown in the game lobby"], ["id", "Id", "File name and map id: lowercase snake_case"],
			["author", "Author", ""]]:
		var e := LineEdit.new()
		e.text_submitted.connect(func(_t: String) -> void: e.release_focus())
		e.focus_exited.connect(_on_meta_edited.bind(f[0], e))
		W.row(info, f[1], e, f[2], 70)
		_meta_fields[f[0]] = e
	var desc := TextEdit.new()
	desc.custom_minimum_size.y = 64
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.focus_exited.connect(_on_meta_edited.bind("description", desc))
	W.row(info, "About", desc, "Description shown in the lobby", 70)
	_meta_fields["description"] = desc
	var players := W.spin(1, MapData.MAX_PLAYERS, 1, 2)
	players.value_changed.connect(func(x: float) -> void:
		if int(x) != doc.map.players:
			doc.edit("Set players", func() -> void:
				doc.map.players = int(x)
				doc.map_changed.emit("meta", Rect2i())))
	W.row(info, "Players", players, "Number of player slots", 70)
	_meta_fields["players"] = players
	var size_l := Label.new()
	size_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	size_l.custom_minimum_size.x = 120
	W.row(info, "Size", size_l, "", 70)
	_meta_fields["size"] = size_l
	var check := W.section(v, "Problems")
	_problems = ItemList.new()
	_problems.auto_height = true
	_problems.fixed_icon_size = Vector2i(16, 16)
	check.add_child(_problems)
	var revalidate := Button.new()
	revalidate.text = "Check map"
	revalidate.icon = Icons.get_icon("check", 16)
	revalidate.tooltip_text = "Run the same checks as tools/validate_maps.py"
	revalidate.pressed.connect(_validate)
	check.add_child(revalidate)
	return page[0]


# --- Right dock ---

func _build_right(parent: Control) -> void:
	var dock := W.dock(300)
	dock.add_theme_stylebox_override("panel", ETheme.box(ETheme.PANEL, 0, ETheme.BORDER, 0, 10, 10))
	parent.add_child(dock)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	dock.add_child(v)
	var mm := W.section(v, "Minimap")
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(280, 280)
	mm.add_child(minimap)
	var props := W.section(v, "Properties")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 220
	props.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	props.size_flags_vertical = Control.SIZE_EXPAND_FILL
	props.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_inspector)
	var hist := W.section(v, "History")
	_history_list = ItemList.new()
	_history_list.custom_minimum_size.y = 150
	_history_list.fixed_icon_size = Vector2i(14, 14)
	_history_list.tooltip_text = "Click a step to undo or redo back to it"
	_history_list.item_clicked.connect(func(i: int, _p: Vector2, _b: int) -> void: _jump_history(i))
	hist.add_child(_history_list)


# --- Tools ---

func _select_brush(b: MapDocument.Brush) -> void:
	view.brush = b
	view.set_tool(MapView.Tool.TERRAIN)
	if _brush_buttons.has(b):
		_brush_buttons[b].button_pressed = true
	if _tabs.current_tab != 0:
		_tabs.current_tab = 0


func _set_select_tool() -> void:
	view.set_tool(MapView.Tool.SELECT)
	_palette.deselect_all()


func _on_tool_finished(what: String) -> void:
	if what == "place_cancelled":
		_palette.deselect_all()


func _set_category(cat: String, show_tab: bool = true) -> void:
	_category = cat
	_category_buttons[cat].button_pressed = true
	view.show_regions = cat == "regions"
	if show_tab and _tabs.current_tab != 1:
		_tabs.current_tab = 1
	var owned := cat in ["units", "buildings"]
	_owner_row.visible = owned
	_faction_row.visible = owned
	_refresh_palette()


func _refresh_owner_options() -> void:
	var sel := _owner_pick.selected
	_owner_pick.clear()
	_owner_pick.add_icon_item(Icons.swatch(14, ETheme.NEUTRAL_COLOR), "Neutral (creeps)")
	for p in doc.map.players:
		_owner_pick.add_icon_item(Icons.swatch(14, ETheme.player_color(p)), "Player %d" % (p + 1))
	_owner_pick.select(clampi(sel if sel >= 0 else 1, 0, _owner_pick.item_count - 1))
	var fsel := maxi(_faction_pick.selected, 0)
	_faction_pick.clear()
	_faction_pick.add_item("All factions")
	if repo != null:
		for f: String in repo.factions():
			_faction_pick.add_item(f.capitalize())
			_faction_pick.set_item_metadata(_faction_pick.item_count - 1, f)
	_faction_pick.select(mini(fsel, _faction_pick.item_count - 1))


func _owner() -> int:
	return _owner_pick.selected - 1


## Builds palette entries for the current category from data/.
func _refresh_palette() -> void:
	_palette.clear()
	_palette_specs.clear()
	var q := _search.text.strip_edges().to_lower()
	var faction_filter: Variant = _faction_pick.get_item_metadata(_faction_pick.selected) if _faction_pick.selected > 0 else null
	var add := func(label: String, icon: Texture2D, spec: Dictionary, tip: String) -> void:
		if not q.is_empty() and not label.to_lower().contains(q) and not tip.to_lower().contains(q):
			return
		var i := _palette.add_item(label, icon)
		_palette.set_item_tooltip(i, tip)
		spec["label"] = label
		_palette_specs.append(spec)
	var owner := _owner()
	var pc := ETheme.player_color(owner)
	match _category:
		"units":
			for id: String in repo.ids("unit"):
				var d: Dictionary = repo.get_data("unit", id)
				if faction_filter != null and d.get("faction") != faction_filter:
					continue
				var tip := "%s\n%s · tier %s · hp %s%s" % [id, str(d.get("faction", "")).capitalize(), d.get("tier", "?"), d.get("hp", "?"),
					" · flying" if d.get("movement") == "air" else ""]
				add.call(str(d.get("name", id)), Icons.get_icon("unit", 18, pc), {"list": "units", "fields": {"unit": id, "owner": owner, "facing": 270.0}}, tip)
		"buildings":
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if faction_filter != null and d.get("faction") != faction_filter:
					continue
				add.call(str(d.get("name", id)), Icons.get_icon("building", 18, pc),
					{"list": "buildings", "fields": {"building": id, "owner": owner}}, "%s\n%s · hp %s" % [id, str(d.get("faction", "")).capitalize(), d.get("hp", "?")])
		"resources":
			for r: Array in [["food", 1500, "Food (small)"], ["food", 2500, "Food (large)"], ["minerals", 1500, "Minerals (small)"],
					["minerals", 2500, "Minerals (large)"]]:
				add.call(r[2], Icons.get_icon("resource", 18, ETheme.INFO if r[0] == "minerals" else Color("#e06a3a")),
					{"list": "resources", "fields": {"resource": r[0], "amount": r[1]}}, "%s node with %d" % [r[0].capitalize(), r[1]])
		"camps":
			for preset in _camp_presets():
				var tip := "%s camp · hero level %d+\n%s" % [str(preset.get("difficulty", "easy")).capitalize(),
					int(preset.get("hero_level", 1)), ", ".join(PackedStringArray(preset.get("structures", []) + preset["units"]))]
				if float(preset.get("respawn", 0.0)) > 0.0:
					tip += "\nRespawns after %ds" % int(preset["respawn"])
				add.call(preset["name"], Icons.get_icon("camp", 18, preset["color"]), {"list": "creep_camp_preset", "fields": preset}, tip)
		"creeps":
			# Neutral creeps by threat class, then level; they join the camp you drop
			# them in (owner is always neutral). Hazards are raid events, listed last.
			var creeps: Array = []
			for id: String in repo.ids("unit"):
				var d: Dictionary = repo.get_data("unit", id)
				if d.get("faction") == "neutral":
					creeps.append(d)
			var class_order := ["bug", "plant", "fungus", "swamp", "soil", "predator", "parasite", "hazard"]
			var cls_of := func(d: Dictionary) -> String: return str(d.get("creep", {}).get("threat_class", "bug"))
			creeps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return [class_order.find(cls_of.call(a)), int(a.get("level", 1)), str(a["id"])] \
					< [class_order.find(cls_of.call(b)), int(b.get("level", 1)), str(b["id"])])
			var class_colors := {"bug": ETheme.NEUTRAL_COLOR, "plant": Color("#6fcf5a"), "fungus": Color("#c9a0e0"),
				"swamp": Color("#6f9a8a"), "soil": Color("#b08050"), "predator": Color("#e07040"), "parasite": Color("#d0d040"),
				"hazard": Color("#ff4060")}
			for d: Dictionary in creeps:
				var c: Dictionary = d.get("creep", {})
				var kinds := PackedStringArray()
				for t in ["plant", "fungus", "swamp", "wood", "night_guard", "nature_guardian", "rooted"]:
					if (d.get("tags", []) as Array).has(t):
						kinds.append(t.replace("_", " "))
				var cls: String = cls_of.call(d)
				var tip := "%s%s\n%s%s · threat %s/5\nLevel %s · %s · hp %s · %s%s\nBounty %s · XP %s\n%s\nCounter: %s" % [d["id"],
					" (%s)" % ", ".join(kinds) if not kinds.is_empty() else "", cls.capitalize(), " · BOSS" if c.get("boss", false) else "",
					c.get("threat_level", "?"), d.get("level", "?"), c.get("size", "?"),
					d.get("hp", "?"), d.get("attack", {}).get("kind", "none"),
					" · sleeps at %s" % d["sleeps_at"] if d.has("sleeps_at") else "", JSON.stringify(c.get("bounty", {})), d.get("xp", "?"),
					c.get("tooltip", d.get("description", "")), c.get("counter", "-")]
				add.call("[%s] %s (Lv %s)%s" % [cls, d.get("name", d["id"]), d.get("level", "?"), " ★" if c.get("boss", false) else ""],
					Icons.get_icon("unit", 18, class_colors.get(cls, ETheme.NEUTRAL_COLOR)),
					{"list": "units", "fields": {"unit": d["id"], "owner": -1, "facing": 270.0}}, tip)
		"mercs":
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if not d.has("mercenary"):
					continue
				var offers: PackedStringArray = []
				for o: Dictionary in d["mercenary"].get("offers", []):
					offers.append("%s ×%d" % [o["unit"], int(o.get("stock", 1))])
				add.call(str(d.get("name", id)), Icons.get_icon("building", 18, Color("#e0c050")),
					{"list": "buildings", "fields": {"building": id, "owner": -1}},
					"%s\nHire: %s\nPlayers hire with a unit within %s" % [id, ", ".join(offers), d["mercenary"].get("hire_radius", 8.0)])
		"structures":
			# Obstacles first, then spawners, then caches; always neutral.
			var groups := {"obstacle": [], "raid_nest": [], "spawner": [], "cache": []}
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if not d.has("destructible"):
					continue
				var dd: Dictionary = d["destructible"]
				var g := "spawner" if dd.has("spawner") else ("obstacle" if d.get("collision", {}).get("blocks_pathing", true) else "cache")
				if (d.get("tags", []) as Array).has("raid_nest"):
					g = "raid_nest"
				groups[g].append(d)
			var colors := {"obstacle": Color("#a08060"), "raid_nest": Color("#ff4060"), "spawner": ETheme.ERROR, "cache": Color("#e0c050")}
			for g: String in ["raid_nest", "obstacle", "spawner", "cache"]:
				for d: Dictionary in groups[g]:
					var dd: Dictionary = d["destructible"]
					var tip := "%s · %s%s\nhp %s · armor %s %s%s%s%s" % [d["id"], g.replace("_", " "),
						"\n%s\nCounter: %s" % [dd.get("tooltip", ""), dd.get("counter", "-")] if dd.has("tooltip") else "", d.get("hp", "?"), d.get("armor", 0),
						d.get("armor_type", "structure"),
						"\nSpawns %d %s every %ss (max %d)" % [dd["spawner"]["count"], dd["spawner"]["unit"], dd["spawner"]["interval"],
							dd["spawner"]["max_alive"]] if dd.has("spawner") else "",
						"\nBounty %s" % JSON.stringify(dd["bounty"]) if dd.has("bounty") else "",
						"\nRegrows after %ss" % dd["respawn"] if float(dd.get("respawn", 0)) > 0 else ""]
					add.call(str(d.get("name", d["id"])), Icons.get_icon("building", 18, colors[g]),
						{"list": "buildings", "fields": {"building": d["id"], "owner": -1}}, tip)
		"tunnels":
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if d.has("tunnel"):
					add.call("%s pair" % d.get("name", id), Icons.get_icon("tunnel", 18, Color("#e0a050")),
						{"list": "tunnel", "fields": {"building": id}},
						"Places two linked entrances: click once for each end.\nTravel %ss · %s" % [d["tunnel"].get("travel_time", "?"),
							"unlimited" if int(d["tunnel"].get("capacity", 0)) == 0 else "capacity %d" % d["tunnel"]["capacity"]])
		"doodads":
			for dd: Array in DOODADS:
				var f := {"doodad": dd[0], "facing": 0.0, "scale": 1.0}
				if dd[2]:
					f["blocking"] = true
				add.call(dd[1], Icons.get_icon("doodad", 18, Color("#8fbf6a")), {"list": "doodads", "fields": f},
					"%s%s" % [dd[0], " · blocks pathing" if dd[2] else ""])
		"starts":
			for p in doc.map.players:
				add.call("Player %d start" % (p + 1), Icons.get_icon("start", 18, ETheme.player_color(p)),
					{"list": "start_locations", "fields": {"player": p}}, "Moves player %d's start location" % (p + 1))
		"regions":
			for s: Array in [[8.0, "Region 8×8"], [16.0, "Region 16×16"], [32.0, "Region 32×32"]]:
				add.call(s[1], Icons.get_icon("region", 18, Color("#5aa8ff")),
					{"list": "regions", "fields": {"name": "region_%d" % doc.map.next_object_id(), "w": s[0], "h": s[0]}},
					"Named area for triggers")


## Camp presets: the neutral ones from data/neutral/camp_presets by
## difficulty first, then generated per faction (level 1 = two tier-1
## fighters, level 2 = a tier-2 unit with two tier-1 escorts, level 3 = the
## tier-3 unit with a tier-2).
func _camp_presets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var colors := {"easy": ETheme.OK, "medium": ETheme.WARN, "hard": ETheme.ERROR, "boss": Color("#b05ae0")}
	var neutral: Array = []
	for id: String in repo.ids("camp_preset"):
		neutral.append(repo.get_data("camp_preset", id))
	var order := ["easy", "medium", "hard", "boss"]
	neutral.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [order.find(a.get("difficulty")), int(a.get("hero_level", 1)), str(a["id"])] \
			< [order.find(b.get("difficulty")), int(b.get("hero_level", 1)), str(b["id"])])
	for p: Dictionary in neutral:
		var diff := str(p.get("difficulty", "easy"))
		var rules: Dictionary = CAMP_DIFFICULTY.get(diff, CAMP_DIFFICULTY["easy"])
		var preset := {"name": str(p.get("name", p["id"])), "level": rules["level"], "difficulty": diff,
			"hero_level": int(p.get("hero_level", 1)), "preset": p["id"], "units": p["units"],
			"structures": p.get("structures", []),
			"guard_radius": float(p.get("guard_radius", rules["guard"])), "leash_radius": float(p.get("leash_radius", rules["leash"])),
			"color": colors.get(diff, ETheme.OK)}
		if float(p.get("respawn", 0.0)) > 0.0:
			preset["respawn"] = float(p["respawn"])
		out.append(preset)
	for f: String in repo.ids("faction"):
		var tiers := {1: [], 2: [], 3: []}
		for id: String in repo.ids("unit"):
			var d: Dictionary = repo.get_data("unit", id)
			if d.get("faction") != f or (d.get("tags", []) as Array).has("worker") or not d.has("attack"):
				continue
			tiers[int(d.get("tier", 1))].append(id)
		var name_of := func(id: String) -> String: return str(repo.get_data("unit", id).get("name", id))
		if tiers[1].size() > 0:
			out.append({"name": "%s ×2" % name_of.call(tiers[1][0]), "level": 1, "units": [tiers[1][0], tiers[1][0]],
				"guard_radius": 6.0, "color": ETheme.OK})
		if tiers[2].size() > 0 and tiers[1].size() > 0:
			out.append({"name": "%s + escorts" % name_of.call(tiers[2][0]), "level": 2,
				"units": [tiers[2][0], tiers[1][0], tiers[1][-1]], "guard_radius": 7.0, "color": ETheme.WARN})
		if tiers[3].size() > 0:
			var units: Array = [tiers[3][0]]
			if tiers[2].size() > 0:
				units.append(tiers[2][0])
			out.append({"name": "%s lair" % name_of.call(tiers[3][0]), "level": 3, "units": units, "guard_radius": 8.0,
				"color": ETheme.ERROR})
	out.append({"name": "Empty camp", "level": 1, "units": [], "guard_radius": 6.0, "color": ETheme.TEXT_DIM})
	return out


func _on_palette_pick(i: int) -> void:
	if i < 0 or i >= _palette_specs.size():
		return
	var spec := _palette_specs[i].duplicate(true)
	view.set_place_spec(spec)
	view.grab_focus()
	status.emit("Placing %s: click the map" % spec["label"])


# --- Inspector ---

func _rebuild_inspector() -> void:
	_rebuilding_inspector = true
	for c in _inspector.get_children():
		c.queue_free()
	var sel := doc.selection
	if sel.is_empty():
		_inspector.add_child(W.dim_label("Nothing selected.\nClick an object in the view, or drag a box around several."))
		_rebuilding_inspector = false
		return
	if sel.size() > 1:
		var counts := {}
		for sid in sel:
			var k := doc.kind_of(sid).replace("_", " ")
			counts[k] = counts.get(k, 0) + 1
		var parts: PackedStringArray = []
		for k: String in counts:
			parts.append("%d %s" % [counts[k], k])
		_inspector.add_child(_header("layout", "%d objects" % sel.size(), ", ".join(parts)))
		_inspector.add_child(_delete_button())
		_rebuilding_inspector = false
		return
	var sid := sel[0]
	var o := doc.object(sid)
	var kind := doc.kind_of(sid)
	match kind:
		"start_locations":
			var p := int(o["player"])
			_inspector.add_child(_header("start", "Player %d start" % (p + 1), "Start location", ETheme.player_color(p)))
			var factions: Array = ["Player's choice"]
			if repo != null:
				factions.append_array(repo.ids("faction"))
			var cur: int = factions.find(o.get("faction", "Player's choice"))
			var opt := W.option(factions, maxi(cur, 0))
			opt.item_selected.connect(func(i: int) -> void:
				doc.edit("Set start faction", func() -> void:
					doc.set_field(sid, "faction", null if i == 0 else factions[i])))
			W.row(_inspector, "Faction", opt, "Fix this slot's faction, or leave it to the player")
		"units":
			var d: Dictionary = repo.get_data("unit", str(o["unit"])) if repo else {}
			_inspector.add_child(_header("unit", str(d.get("name", o["unit"])), "Unit #%d · %s" % [sid, o["unit"]],
				ETheme.player_color(int(o.get("owner", -1)))))
			_id_option("Unit", sid, "unit", repo.ids("unit") if repo else [])
			if not o.has("camp"):
				_owner_option(sid)
			else:
				W.row(_inspector, "Camp", _link_label("Creep camp #%d" % o["camp"], int(o["camp"])))
		"buildings":
			var d: Dictionary = repo.get_data("building", str(o["building"])) if repo else {}
			_inspector.add_child(_header("tunnel" if d.has("tunnel") else "building", str(d.get("name", o["building"])),
				"Building #%d · %s" % [sid, o["building"]], ETheme.player_color(int(o.get("owner", -1)))))
			_id_option("Building", sid, "building", repo.ids("building") if repo else [])
			_owner_option(sid)
			if o.has("camp"):
				W.row(_inspector, "Camp", _link_label("Creep camp #%d" % o["camp"], int(o["camp"])))
			if o.has("linked_to"):
				var row := HBoxContainer.new()
				row.add_child(_link_label("Tunnel %d → #%d" % [o.get("tunnel_id", 0), o["linked_to"]], int(o["linked_to"])))
				var unlink := W.icon_button("close", "Unlink this tunnel pair")
				unlink.pressed.connect(func() -> void:
					doc.edit("Unlink tunnel", func() -> void:
						var other := doc.object(int(o["linked_to"]))
						for e in [o, other]:
							e.erase("linked_to")
							e.erase("tunnel_id")
						doc.map_changed.emit("objects", Rect2i())))
				row.add_child(unlink)
				W.row(_inspector, "Linked to", row)
			elif d.has("tunnel"):
				_inspector.add_child(W.dim_label("Unlinked entrance. Select two entrances and press L to link them."))
		"resources":
			_inspector.add_child(_header("resource", "%s node" % str(o["resource"]).capitalize(), "Resource #%d" % sid,
				ETheme.INFO if o["resource"] == "minerals" else Color("#e06a3a")))
			var kinds := ["food", "minerals"]
			_choice("Resource", sid, "resource", kinds)
			_number("Amount", sid, "amount", 1, 100000, 100, true)
		"creep_camps":
			_inspector.add_child(_header("camp", str(o.get("name", "Creep camp")), "Creep camp #%d" % sid,
				preload("object_visuals.gd").CAMP_COLORS[clampi(int(o.get("level", 1)) - 1, 0, 2)]))
			_text("Name", sid, "name")
			_choice("Difficulty", sid, "difficulty", CAMP_DIFFICULTY.keys())
			_number("Hero level", sid, "hero_level", 1, 10, 1, true)
			_number("Guard radius", sid, "guard_radius", 1, 40, 0.5)
			_number("Leash radius", sid, "leash_radius", 1, 60, 0.5)
			_number("Respawn", sid, "respawn", 0, 900, 10, false, " s")
			var hunt := CheckBox.new()
			hunt.text = "Hunts stragglers and workers"
			hunt.button_pressed = bool(o.get("hunt", false))
			hunt.toggled.connect(func(on: bool) -> void:
				doc.edit("Set camp hunt", func() -> void: doc.set_field(sid, "hunt", true if on else null)))
			_inspector.add_child(hunt)
			if o.has("patrol"):
				_inspector.add_child(W.dim_label("Roams a %d-waypoint patrol loop (edit in the map file or the generator)." % (o["patrol"] as Array).size()))
			_number("Level", sid, "level", 1, 3, 1, true)
			var members: PackedStringArray = []
			for u in doc.map.units:
				if u.get("camp") == sid:
					members.append(str(u["unit"]))
			_inspector.add_child(W.dim_label("Creeps: %s" % (", ".join(members) if not members.is_empty() else "none yet. Place neutral units inside the ring.")))
		"doodads":
			_inspector.add_child(_header("doodad", str(o["doodad"]).capitalize(), "Doodad #%d" % sid))
			var kinds: Array = []
			for dd: Array in DOODADS:
				kinds.append(dd[0])
			_choice("Type", sid, "doodad", kinds)
			_number("Scale", sid, "scale", 0.1, 10, 0.1)
			var block := CheckBox.new()
			block.text = "Blocks ground pathing"
			block.button_pressed = bool(o.get("blocking", false))
			block.toggled.connect(func(on: bool) -> void:
				doc.edit("Toggle blocking", func() -> void: doc.set_field(sid, "blocking", true if on else null)))
			_inspector.add_child(block)
		"regions":
			_inspector.add_child(_header("region", str(o["name"]), "Region #%d" % sid, Color("#5aa8ff")))
			_text("Name", sid, "name")
			_number("Width", sid, "w", 0.5, 512, 0.5)
			_number("Height", sid, "h", 0.5, 512, 0.5)
	_number("X", sid, "x", 0, doc.map.world_size().x, 0.05)
	_number("Y", sid, "y", 0, doc.map.world_size().y, 0.05)
	if kind in ["units", "buildings", "doodads"]:
		_number("Facing", sid, "facing", 0, 359, 1, false, "°")
	_inspector.add_child(_delete_button())
	_rebuilding_inspector = false


func _header(icon: String, title: String, sub: String, color: Color = ETheme.TEXT) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = Icons.get_icon(icon, 28, color)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 16)
	t.clip_text = true
	v.add_child(t)
	v.add_child(W.dim_label(sub))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	return h


func _delete_button() -> Button:
	var b := Button.new()
	b.text = "Delete"
	b.icon = Icons.get_icon("delete", 16, ETheme.ERROR)
	b.tooltip_text = "Delete the selection  (Del)"
	b.pressed.connect(delete_selection)
	return b


func _link_label(text: String, target: int) -> LinkButton:
	var l := LinkButton.new()
	l.text = text
	l.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	l.add_theme_color_override("font_color", ETheme.ACCENT)
	l.pressed.connect(func() -> void:
		doc.set_selection([target])
		var o := doc.object(target)
		if not o.is_empty():
			view.focus_on(Vector2(o["x"], o["y"])))
	return l


func _number(label: String, sid: int, key: String, lo: float, hi: float, step: float, integer: bool = false, suffix: String = "") -> void:
	var o := doc.object(sid)
	var s := W.spin(lo, hi, step, float(o.get(key, lo)), suffix)
	s.rounded = integer
	s.value_changed.connect(func(x: float) -> void:
		if _rebuilding_inspector:
			return
		var value: Variant = int(x) if integer else snappedf(x, step)
		var change := func() -> void:
			if key == "x" or key == "y":
				var cur := doc.object(sid)
				var p := Vector2(cur["x"], cur["y"])
				if key == "x":
					p.x = x
				else:
					p.y = x
				doc.move_object(sid, p)
			else:
				doc.set_field(sid, key, value)
		doc.edit("Set %s" % label.to_lower(), change, "inspector/%d/%s" % [sid, key]))
	s.get_line_edit().focus_exited.connect(doc.history.break_merge)
	W.row(_inspector, label, s)


func _text(label: String, sid: int, key: String) -> void:
	var e := LineEdit.new()
	e.text = str(doc.object(sid).get(key, ""))
	var apply := func() -> void:
		if e.text != str(doc.object(sid).get(key, "")) and not e.text.strip_edges().is_empty():
			doc.edit("Rename", func() -> void: doc.set_field(sid, key, e.text.strip_edges()))
	e.text_submitted.connect(func(_t: String) -> void: apply.call())
	e.focus_exited.connect(apply)
	W.row(_inspector, label, e)


func _choice(label: String, sid: int, key: String, options: Array) -> void:
	var o := doc.object(sid)
	var opt := W.option(options, maxi(options.find(o.get(key)), 0))
	opt.item_selected.connect(func(i: int) -> void:
		doc.edit("Set %s" % label.to_lower(), func() -> void: doc.set_field(sid, key, options[i])))
	W.row(_inspector, label, opt)


## Like _choice, but lists records by display name (id in the tooltip).
func _id_option(label: String, sid: int, key: String, ids: Array) -> void:
	var o := doc.object(sid)
	var opt := OptionButton.new()
	var data_type := "unit" if key == "unit" else "building"
	for id: String in ids:
		opt.add_item(str(repo.get_data(data_type, id).get("name", id)))
		opt.set_item_tooltip(opt.item_count - 1, id)
	opt.select(maxi(ids.find(o.get(key)), 0))
	opt.tooltip_text = str(o.get(key))
	opt.item_selected.connect(func(i: int) -> void:
		doc.edit("Set %s" % label.to_lower(), func() -> void: doc.set_field(sid, key, ids[i])))
	W.row(_inspector, label, opt)


func _owner_option(sid: int) -> void:
	var o := doc.object(sid)
	var opt := OptionButton.new()
	opt.add_icon_item(Icons.swatch(14, ETheme.NEUTRAL_COLOR), "Neutral")
	for p in doc.map.players:
		opt.add_icon_item(Icons.swatch(14, ETheme.player_color(p)), "Player %d" % (p + 1))
	opt.select(clampi(int(o.get("owner", -1)) + 1, 0, opt.item_count - 1))
	opt.item_selected.connect(func(i: int) -> void:
		doc.edit("Set owner", func() -> void: doc.set_field(sid, "owner", i - 1)))
	W.row(_inspector, "Owner", opt)


# --- History, problems, meta ---

func _refresh_history() -> void:
	_history_list.clear()
	var i := _history_list.add_item("Opened map", Icons.get_icon("open", 14, ETheme.TEXT_DIM))
	for label in doc.history.labels():
		_history_list.add_item(label, Icons.get_icon("history", 14, ETheme.TEXT_DIM))
	var current := _history_list.item_count - 1
	for label in doc.history.redo_labels():
		var r := _history_list.add_item(label, Icons.get_icon("redo", 14, ETheme.TEXT_DIM))
		_history_list.set_item_custom_fg_color(r, Color(ETheme.TEXT_DIM, 0.6))
	_history_list.select(current)
	_history_list.ensure_current_is_visible()
	title_changed.emit()
	minimap.mark_dirty()


func _jump_history(index: int) -> void:
	# Row 0 is the opened map; row n is the state after step n.
	var current := doc.history.labels().size()
	while current > index and doc.history.undo():
		current -= 1
	while current < index and doc.history.redo():
		current += 1
	_refresh_history()


func _on_map_changed(what: String, _rect: Rect2i) -> void:
	minimap.mark_dirty()
	if what == "objects" and not _rebuilding_inspector and doc.selection.size() == 1 and not doc.is_editing():
		_rebuild_inspector()
	if what == "meta":
		_load_meta()
		_refresh_owner_options()


func _on_map_replaced() -> void:
	minimap.set_map(doc.map)
	_refresh_terrain_list()
	_refresh_owner_options()
	_load_meta()
	_set_category(_category, false)
	_rebuild_inspector()
	_refresh_history()
	_validate()
	title_changed.emit()


func _refresh_terrain_list() -> void:
	_terrain_list.clear()
	for i in doc.map.terrain_types.size():
		var t: Dictionary = doc.map.terrain_types[i]
		var idx := _terrain_list.add_item("%s" % t.get("name", t["id"]), Icons.swatch(18, Color(str(t.get("color", "#808080")))))
		var paths: Array = t.get("pathing", [])
		var water_note := "\nWater shows where the ground is below water level: paint, then Lower." if not paths.has("ground") else ""
		_terrain_list.set_item_tooltip(idx, "%s\nWalkable: %s · Buildable: %s · Diggable: %s · Speed ×%s" % [t["id"],
			"yes" if paths.has("ground") else "flyers only", "yes" if t.get("buildable", false) else "no",
			"yes" if t.get("diggable", false) else "no", t.get("speed", 1.0)] + water_note)
	_terrain_list.select(clampi(view.paint_index, 0, _terrain_list.item_count - 1))


func _load_meta() -> void:
	(_meta_fields["name"] as LineEdit).text = doc.map.name
	(_meta_fields["id"] as LineEdit).text = doc.map.id
	(_meta_fields["author"] as LineEdit).text = doc.map.author
	(_meta_fields["description"] as TextEdit).text = doc.map.description
	(_meta_fields["players"] as SpinBox).set_value_no_signal(doc.map.players)
	(_meta_fields["size"] as Label).text = "%d × %d cells · %d × %d m" % [doc.map.width, doc.map.height,
		doc.map.world_size().x, doc.map.world_size().y]


func _on_meta_edited(key: String, field: Control) -> void:
	var value: String = (field as LineEdit).text if field is LineEdit else (field as TextEdit).text
	value = value.strip_edges()
	if value == str(doc.map.get(key)):
		return
	if key == "id" and not MapData._is_id(value):
		status.emit("Map id must be lowercase snake_case, e.g. twin_hollows")
		_load_meta()
		return
	doc.edit("Set map %s" % key, func() -> void:
		doc.map.set(key, value)
		doc.map_changed.emit("meta", Rect2i()))
	title_changed.emit()


func data_ids() -> Dictionary:
	var ids := {"units": {}, "buildings": {}, "factions": {}, "tunnel_buildings": {}, "air_units": {}}
	if repo == null:
		return ids
	for u: String in repo.ids("unit"):
		ids["units"][u] = true
		if repo.get_data("unit", u).get("movement") == "air":
			ids["air_units"][u] = true
	for b: String in repo.ids("building"):
		ids["buildings"][b] = true
		if repo.get_data("building", b).has("tunnel"):
			ids["tunnel_buildings"][b] = true
	for f: String in repo.ids("faction"):
		ids["factions"][f] = true
	return ids


## Returns the problem count.
func _validate() -> int:
	_problems.clear()
	var problems := doc.problems(data_ids())
	if problems.is_empty():
		var ok := _problems.add_item("No problems found", Icons.get_icon("check", 16, ETheme.OK))
		_problems.set_item_tooltip(ok, "This map passes the same checks as tools/validate_maps.py and will load in the game.")
	for p in problems:
		var i := _problems.add_item(p, Icons.get_icon("warning", 16, ETheme.WARN))
		_problems.set_item_tooltip(i, p)
	return problems.size()


func _on_hover(w: Vector2, valid: bool) -> void:
	if not valid:
		hover.emit("")
		return
	var t := doc.map.terrain_type_at(w)
	hover.emit("x %.1f  y %.1f   ·   height %.2f   ·   %s" % [w.x, w.y, doc.map.height_at(w), t.get("name", t["id"])])


# --- Commands used by the shell (menus and shortcuts) ---

func delete_selection() -> void:
	if doc.selection.is_empty():
		return
	var n := doc.selection.size()
	doc.edit("Delete %d object(s)" % n, func() -> void: doc.delete_objects(doc.selection.duplicate()))
	status.emit("Deleted %d object(s)" % n)


func duplicate_selection() -> void:
	var src := doc.selection.filter(func(s: int) -> bool: return s > 0 and doc.kind_of(s) != "creep_camps")
	if src.is_empty():
		return
	doc.begin_edit("Duplicate %d object(s)" % src.size())
	var fresh: Array[int] = []
	for sid: int in src:
		var o := doc.object(sid).duplicate(true)
		var list := doc.kind_of(sid)
		o.erase("id")
		o.erase("linked_to")
		o.erase("tunnel_id")
		o["x"] = MapDocument._round_pos(minf(float(o["x"]) + 2.0, doc.map.world_size().x))
		o["y"] = MapDocument._round_pos(minf(float(o["y"]) + 2.0, doc.map.world_size().y))
		fresh.append(doc.add_object(list, o))
	doc.commit_edit()
	doc.set_selection(fresh)
	status.emit("Duplicated %d object(s)" % fresh.size())


func link_selected_tunnels() -> void:
	var b := doc.selection.filter(func(s: int) -> bool: return doc.kind_of(s) == "buildings")
	if b.size() != 2:
		status.emit("Select exactly two tunnel entrances to link them")
		return
	doc.edit("Link tunnel", func() -> void: doc.link_tunnel(b[0], b[1]))
	status.emit("Linked entrances #%d and #%d" % [b[0], b[1]])


func frame_selection() -> void:
	if doc.selection.is_empty():
		view.frame_all()
		return
	var c := Vector2.ZERO
	for sid in doc.selection:
		var o := doc.object(sid)
		c += Vector2(o["x"], o["y"])
	view.focus_on(c / doc.selection.size())
	view.rig.set_distance(28.0)


func toggle_grid() -> void:
	var cb: CheckBox = _meta_fields["grid_toggle"]
	cb.button_pressed = not cb.button_pressed


func resize_brush(delta: float) -> void:
	_size_slider.value = clampf(_size_slider.value + delta, _size_slider.min_value, _size_slider.max_value)


func select_brush_index(i: int) -> void:
	if i >= 0 and i < BRUSHES.size():
		_select_brush(BRUSHES[i][0])


func set_category(cat: String) -> void:
	_set_category(cat)


func undo() -> void:
	if doc.history.undo():
		status.emit("Undid: %s" % doc.history.redo_label())


func redo() -> void:
	if doc.history.redo():
		status.emit("Redid: %s" % doc.history.undo_label())


func is_dirty() -> bool:
	return doc.history.is_dirty()


func problem_count() -> int:
	return _validate()


func file_label() -> String:
	return Paths.relative(doc.path) if not doc.path.is_empty() else "%s (unsaved)" % doc.map.id
