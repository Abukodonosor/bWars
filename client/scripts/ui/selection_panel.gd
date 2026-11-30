## Centre of the bottom HUD, in two rows. Top: a live 3D portrait of the
## active type (unit_portrait.gd), then its details and stat chips
## (selection_details.gd); a group shows the very same block for its focused
## unit (the Tab subgroup's first, or the one clicked), the stats as a shared
## value or a min-max range over the group, with one row of portrait tiles
## under it (selection_grid.gd). A thin gold divider. Bottom: the spell
## strip, a dark inset across the full width that ability_bar.gd docks into
## as one row of large buttons; it keeps its height even when empty, so the
## panel never jumps.
extends VBoxContainer

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const UnitPortrait = preload("unit_portrait.gd")
const SelectionGrid = preload("selection_grid.gd")
const SelectionDetails = preload("selection_details.gd")

signal tile_clicked(ids: Array[int], shift: bool, ctrl: bool)

const GOLD := Color("c9a24a")
## Spell button side as a share of the frame's inner height (hud_layout.gd).
const SPELL_SHARE := 0.245
const SPELL_MIN := 52.0
const SPELL_MAX := 56.0
## Group portrait tiles: their side is what the top row leaves under the
## details block, within these bounds.
## Height of the unit block (name, owner line, HP + status, mana) when it
## is not laid out yet.
const DETAILS_H := 94.0
const TILE_MIN := 26.0
const TILE_MAX := 40.0
## The portrait never takes the width the details and stat chips need.
const PORTRAIT_MAX_W := 80.0

var world: World:
	set(value):
		world = value
		if _details != null:
			_details.world = value
var local_player := 0:
	set(value):
		local_player = value
		if _details != null:
			_details.local_player = value
## Player species (species-only mutations); set by the game.
var species := ""

var _ids: Array[int] = []
## Active subgroup (Tab); its first unit drives the portrait.
var _active: Array[int] = []
var _top: HBoxContainer
## Holds the top row at a fixed height (fit_height): a plain Control, so what
## is inside (buffs, evolution bars, a long status) can never resize the
## panel or move the spell strip; overflow is clipped, never pushed down.
var _top_clip: Control
var _portrait: UnitPortrait
## Gold arrow on the portrait when the unit can evolve (evolve_arrow.gd);
## the options themselves are in the Evolve side panel (E).
var _evo_arrow: Control
var _role_tag: Control
var _role := ""
var _details: SelectionDetails
var _grid: SelectionGrid
var _empty_hint: Label
## Right of the portrait: the unit block, then a group's tile row.
var info_column: VBoxContainer
## The group's tiles and, beside them, its hints (tab_hint.gd).
var group_row: HBoxContainer
## The spell strip's content box (ability_bar.gd is added here by hud.gd).
var spell_area: VBoxContainer
var _strip: PanelContainer
## Status line of the details (tests read it).
var _status: Label:
	get:
		return _details._status


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	_top_clip = Control.new()
	_top_clip.name = "TopClip"
	_top_clip.clip_contents = true
	_top_clip.custom_minimum_size.y = DETAILS_H + 30.0
	_top_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_top_clip)
	_top = HBoxContainer.new()
	_top.name = "TopRow"
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.add_theme_constant_override("separation", 10)
	_top_clip.add_child(_top)
	_build_portrait()
	var info_row := HBoxContainer.new()
	info_row.name = "InfoRow"
	info_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.add_theme_constant_override("separation", 10)
	info_row.clip_contents = true
	_top.add_child(info_row)
	info_column = VBoxContainer.new()
	info_column.name = "InfoColumn"
	info_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_column.add_theme_constant_override("separation", 2)
	info_row.add_child(info_column)
	_details = SelectionDetails.new()
	_details.world = world
	_details.local_player = local_player
	info_column.add_child(_details)
	info_row.add_child(_details.chips)
	group_row = HBoxContainer.new()
	group_row.name = "GroupRow"
	group_row.add_theme_constant_override("separation", 8)
	info_column.add_child(group_row)
	_grid = SelectionGrid.new()
	_grid.name = "SelectionGrid"
	group_row.add_child(_grid)
	_grid.tile_action.connect(func(ids: Array[int], shift: bool, ctrl: bool) -> void: tile_clicked.emit(ids, shift, ctrl))
	_empty_hint = Label.new()
	_empty_hint.theme_type_variation = &"MutedLabel"
	_empty_hint.text = "Nothing selected\nLeft-click or drag to select. Double-click selects all of a type.\nCtrl+1-9 sets a control group, 1-9 recalls it."
	_empty_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	SelectionDetails._readable(_empty_hint, 15, Color("c9b48a"))
	_top.add_child(_empty_hint)
	_build_strip()
	set_selection([] as Array[int])


func _build_strip() -> void:
	var line := ColorRect.new()
	line.name = "Divider"
	line.color = Color(GOLD, 0.7)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	_strip = PanelContainer.new()
	_strip.name = "SpellStrip"
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.025, 0.02, 0.6)
	bg.border_color = Color(0, 0, 0, 0.7)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	bg.set_content_margin_all(4)
	_strip.add_theme_stylebox_override("panel", bg)
	add_child(_strip)
	spell_area = VBoxContainer.new()
	spell_area.name = "SpellArea"
	_strip.add_child(spell_area)


func set_selection(ids: Array[int], active: Array[int] = []) -> void:
	_ids = ids.duplicate()
	_active = active.duplicate() if not active.is_empty() else ids.duplicate()
	var multi := _ids.size() > 1
	var any := not _ids.is_empty()
	_portrait.visible = any
	# A group keeps the solo block (for its focused unit) above its tiles.
	_details.visible = any
	_details.name_suffix = "  ×%d" % _ids.size() if multi else ""
	_details.group_ids = _ids if multi else ([] as Array[int])
	_grid.visible = multi
	group_row.visible = multi
	_empty_hint.visible = not any
	info_column.visible = any
	info_column.get_parent().visible = any
	if not any:
		_details.chips.visible = false
	if multi:
		_grid.world = world
		_grid.focus_id = focused_id()
		_grid.set_selection(_ids, _active)
	_update_portrait()
	update_values()


## Per-frame refresh of the numbers (HP, progress, status).
func update_values() -> void:
	if world == null or _ids.is_empty():
		return
	_evo_arrow.world = world
	_evo_arrow.player = local_player
	_evo_arrow.unit_id = _active[0] if not _active.is_empty() else -1
	if _ids.size() > 1:
		_grid.update(get_process_delta_time())
	var e := world.get_entity(focused_id())
	if e == null:
		return
	match e.kind:
		Entity.Kind.UNIT:
			_details.show_unit(e)
		Entity.Kind.BUILDING:
			_details.show_building(e)
		Entity.Kind.RESOURCE:
			_details.show_resource(e)


## The unit the block describes: the active subgroup's first (Tab), which
## is the one clicked when a group's tile is clicked (game_picking.gd).
func focused_id() -> int:
	return _active[0] if not _active.is_empty() else (_ids[0] if not _ids.is_empty() else -1)


func _update_portrait() -> void:
	if world == null or _active.is_empty():
		return
	var e := world.get_entity(_active[0])
	if e == null:
		return
	_portrait.world = world
	_portrait.show_entity(e)
	var h = world.data.heroes.get(e.type_id)
	_role = str(h.role) if h != null else ""
	_role_tag.queue_redraw()
	_portrait.tooltip_text = _portrait_tip(e)


## Hovering the portrait explains what is selected (text from data).
func _portrait_tip(e: Entity) -> String:
	var UnitInfo = preload("unit_info.gd")
	var ResourceInfoS = preload("res://scripts/resource_info.gd")
	match e.kind:
		Entity.Kind.UNIT:
			return _details.unit_tooltip(world.data.units[e.type_id])
		Entity.Kind.BUILDING:
			var b: GameData.BuildingDef = world.data.buildings[e.type_id]
			return "\n".join([b.name, UnitInfo.description(b), UnitInfo.tooltip_line(b)].filter(func(l: String) -> bool: return not l.is_empty()))
	return "%s\nWorkers gather it and carry it to a drop-off. Right-click it with workers selected." % ResourceInfoS.display_name(e.resource_kind)


func _build_portrait() -> void:
	_portrait = UnitPortrait.new()
	_portrait.name = "Portrait"
	_portrait.custom_minimum_size = Vector2(80, 80)
	_top.add_child(_portrait)
	_evo_arrow = preload("evolve_arrow.gd").new()
	_evo_arrow.name = "EvolveArrow"
	_portrait.add_child(_evo_arrow)
	# Hero role badge in the portrait's bottom-left corner (hero_role_badge.gd).
	_role_tag = Control.new()
	_role_tag.name = "RoleTag"
	_role_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_role_tag.set_anchors_preset(Control.PRESET_FULL_RECT)
	_role_tag.draw.connect(func() -> void:
		preload("hero_role_badge.gd").draw(_role_tag, Vector2(3, _role_tag.size.y - 19), _role, 16.0))
	_portrait.add_child(_role_tag)


## hud_layout.gd: spell buttons scale with the frame's inner height (two rows
## reserved under the divider); the portrait fills what is left above.
func fit_height(h: float) -> void:
	var side := clampf(floorf(h * SPELL_SHARE), SPELL_MIN, SPELL_MAX)
	var bar := spell_area.get_child(0) if spell_area.get_child_count() > 0 else null
	if bar != null and bar.has_method("dock"):
		bar.dock(8, Vector2(side, side))
	# Header line (title, passive icons), one row of buttons, the strip's
	# padding and border.
	var strip_h := 22.0 + 3.0 + side + 4.0 + 10.0
	_strip.custom_minimum_size = Vector2(0, strip_h)
	var top_h := maxf(h - strip_h - 4.0 - 6.0, 60.0)
	_top_clip.custom_minimum_size.y = top_h
	_portrait.custom_minimum_size = Vector2(minf(roundf(top_h * 0.9), PORTRAIT_MAX_W), top_h)
	# The group's portrait row takes what the details block leaves.
	var tile := clampf(top_h - maxf(_details.get_combined_minimum_size().y, DETAILS_H) - 4.0, TILE_MIN, TILE_MAX)
	_grid.set_tile_size(Vector2(tile, tile))
