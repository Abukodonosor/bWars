## Evolution info for the centre panel: a one-line row under the HP bar
## (element, traits, next step bars) and a gold "Ready to evolve" badge at the
## top right of the name row. Both are fixed-size, never autowrapped: inside
## an HBox an autowrap Label gets zero width and stacks one letter per line.
## Only own units that can evolve right now show the badge; buildings and
## resources hide both (hide_all()).
extends RefCounted

const EvolutionText = preload("evolution_logic.gd")
const BADGE_GOLD := Color("f2c14e")

var row: Label
var badge: PanelContainer
var _key := ""


## Builds the row (inserted into `details` right after `after`) and the badge
## (appended to `name_row`, pushed right by a spacer).
func build(details: VBoxContainer, after: Control, name_row: HBoxContainer) -> void:
	row = Label.new()
	row.name = "Evolution"
	row.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.clip_text = true
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.custom_minimum_size.x = 240
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_font_size_override("font_size", 13)
	row.add_theme_constant_override("outline_size", 3)
	row.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	row.visible = false
	details.add_child(row)
	details.move_child(row, after.get_index() + 1)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(spacer)
	badge = PanelContainer.new()
	badge.name = "EvolveBadge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.tooltip_text = "This unit can evolve now: right-click a mutation building (or Evolve, T)."
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.16, 0.03, 0.9)
	sb.border_color = BADGE_GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	badge.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "Ready to evolve"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = 104
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", BADGE_GOLD)
	badge.add_child(l)
	badge.visible = false
	name_row.add_child(badge)


func show_for(world, e, player: int) -> void:
	# The row scans buildings and requirements: twice a second is plenty.
	var key := "%d:%d" % [e.id, world.tick / 10]
	if key == _key:
		return
	_key = key
	var text := EvolutionText.row_text(world, e, player, false)
	row.visible = not text.is_empty()
	row.text = text
	row.tooltip_text = text
	row.modulate = EvolutionText.row_color(world, e)
	var ids: Array[int] = [e.id]
	badge.visible = e.owner == player and world.mutation_progress(e.id) < 0.0 \
		and not EvolutionText.ready_ids(world, player, ids).is_empty()


func hide_all() -> void:
	_key = ""
	if row != null:
		row.visible = false
		badge.visible = false
