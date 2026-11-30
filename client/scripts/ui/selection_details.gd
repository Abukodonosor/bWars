## Single-selection details of the centre panel (selection_panel.gd): name,
## owner and faction, HP and mana bars with numbers, status, buffs and
## progress rows, plus the stat chips grid the panel places beside them.
## Units: selection_unit_view.gd; buildings and resource nodes here.
extends VBoxContainer

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const ResourceInfo = preload("res://scripts/resource_info.gd")
const ResourceIcon = preload("resource_icon.gd")
const StatIcon = preload("stat_icon.gd")
const UnitView = preload("selection_unit_view.gd")
const Purpose = preload("building_purpose.gd")

const HP_GREEN := Color("4fd64a")
const STAT_ICON_KIND := {"damage": "damage", "range": "range", "dps": "dps", "armor": "armor",
	"regen": "regen", "speed": "speed", "supply": "supply", "pool": "magic"}

var world: World
var local_player := 0
var name_suffix := ""   # "  ×4" after a group's name (selection_panel.gd)
var _name: Label
## Food leaf / mineral crystal glyph left of the name, for resource nodes.
var _name_icon: Control
var _subtitle: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _stats: Label
var _status: Label
var _progress_box: VBoxContainer
## Unit stat chips: damage (type, kind), range, DPS, armor (type), regen,
## speed, supply; each with its own tooltip (damage table, armor formula).
var chips: GridContainer
var _chip_labels := {}
## The icon + label row of each chip: the row hides with its label.
var _chip_rows := {}
var _mana_bar: ProgressBar
var _mana_text: Label
var _extras: HBoxContainer   # buff icons beside the mana bar (no item inventory)
var _buffs: HBoxContainer


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 2)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	add_child(name_row)
	_name_icon = ResourceIcon.new()
	_name_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name_icon.visible = false
	name_row.add_child(_name_icon)
	_name = Label.new()
	_name.theme_type_variation = &"TitleLabel"
	name_row.add_child(_name)
	_subtitle = Label.new()
	_subtitle.theme_type_variation = &"MutedLabel"
	_subtitle.clip_text = true
	_subtitle.custom_minimum_size.x = 170
	_readable(_subtitle, 15, Color("d6c29c"))
	add_child(_subtitle)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(170, 18)
	_hp_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var fill := StyleBoxFlat.new()
	fill.bg_color = HP_GREEN.darkened(0.15)
	fill.set_corner_radius_all(3)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	_hp_text = _centered_label()
	_hp_bar.add_child(_hp_text)
	# Status ("Harvesting minerals") beside the HP bar, not on its own line:
	# the spell book below needs the height.
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 12)
	add_child(hp_row)
	hp_row.add_child(_hp_bar)
	_status = Label.new()
	_status.theme_type_variation = &"ValueLabel"
	_status.add_theme_color_override("font_color", Color("e8a33a"))
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.clip_text = true
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(_status)
	_mana_bar = ProgressBar.new()
	_mana_bar.show_percentage = false
	_mana_bar.custom_minimum_size = Vector2(170, 12)
	_mana_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var mana_fill := StyleBoxFlat.new()
	mana_fill.bg_color = Color("3a6fd8")
	mana_fill.set_corner_radius_all(3)
	_mana_bar.add_theme_stylebox_override("fill", mana_fill)
	_mana_text = _centered_label()
	_mana_text.add_theme_font_size_override("font_size", 11)
	_mana_bar.add_child(_mana_text)
	# Buff icons share the mana bar's row: the block keeps its height.
	var mana_row := HBoxContainer.new()
	mana_row.add_theme_constant_override("separation", 10)
	add_child(mana_row)
	mana_row.add_child(_mana_bar)
	# Stats as a grid of chips, two to a row: a drawn icon (sword damage,
	# bow range, boots speed, ...) and the number. The panel places it beside
	# these details, so the spell strip below keeps its height.
	chips = GridContainer.new()
	chips.name = "StatChips"
	chips.columns = 2
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 1)
	chips.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for key in ["damage", "range", "dps", "armor", "regen", "speed", "supply", "pool"]:
		var big: bool = key == "pool"
		var row := HBoxContainer.new()
		row.name = key.capitalize() + "Row"
		row.add_theme_constant_override("separation", 5)
		var icon := StatIcon.new(STAT_ICON_KIND[key], 20.0 if big else 16.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var chip := RichTextLabel.new()
		chip.name = key.capitalize() + "Chip"
		chip.bbcode_enabled = true
		chip.fit_content = true
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
		chip.scroll_active = false
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.add_theme_font_size_override("normal_font_size", 15 if big else 12)
		chip.add_theme_color_override("default_color", Color("bfe0ff") if big else Color("efe2c4"))
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.35)
		bg.set_corner_radius_all(3)
		bg.content_margin_left = 5
		bg.content_margin_right = 5
		chip.add_theme_stylebox_override("normal", bg)
		row.add_child(chip)
		chips.add_child(row)
		_chip_rows[key] = row
		_chip_labels[key] = chip
	_stats = Label.new()
	_stats.mouse_filter = Control.MOUSE_FILTER_PASS
	# Long stat lines wrap instead of widening the HUD past the screen.
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.custom_minimum_size.x = 170
	_readable(_stats, 15, Color("efe2c4"))
	add_child(_stats)
	_extras = HBoxContainer.new()
	_extras.add_theme_constant_override("separation", 16)
	mana_row.add_child(_extras)
	_buffs = HBoxContainer.new()
	_buffs.name = "Buffs"
	_buffs.add_theme_constant_override("separation", 3)
	_buffs.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_extras.add_child(_buffs)
	_progress_box = VBoxContainer.new()
	add_child(_progress_box)

func show_unit(e: Entity) -> void:
	UnitView.show_unit(self, e)


## A group: chips whose values differ over `ids` become min-max ranges.
func show_group_ranges(ids: Array[int]) -> void:
	UnitView.show_ranges(self, ids)


## Full stats and the data description (the portrait's tooltip too).
func unit_tooltip(d: GameData.UnitDef) -> String:
	return UnitView.unit_tooltip(self, d)


func show_building(e: Entity) -> void:
	preload("res_badges.gd").building(_name_icon, world.data.buildings[e.type_id], e.constructing)
	chips.visible = false
	_stats.visible = true
	_mana_bar.visible = false
	_extras.visible = false
	var d: GameData.BuildingDef = world.data.buildings[e.type_id]
	_name.text = d.name
	_subtitle.text = "%s  ·  %s%s" % [_owner_text(e.owner), _faction_text(d.faction),
		"  ·  Tier %d" % d.base_tier if d.base_tier > 0 else ""]
	_set_hp(e.hp, d.hp)
	# What it is for (the build tooltip's sentence), then its armor.
	_stats.text = "%s\nArmor %d" % [Purpose.sentence(world.data, d), d.armor]
	if e.constructing:
		var pct := 100 * e.build_progress / maxi(e.build_total, 1)
		var crew: Dictionary = preload("health_bars.gd").crew_text(world, e)
		_status.text = "Under construction  %d%%  ·  %s%s" % [pct, crew["text"],
			": right-click it with more workers" if crew["short"] else ""]
		_set_progress_rows([{"label": "Constructing", "elapsed": e.build_progress, "total": e.build_total}])
		return
	var rows: Array[Dictionary] = []
	if e.owner == local_player:
		rows = world.mutations_in(e.id)
		for i in e.production.size():
			var ud: GameData.UnitDef = world.data.units[e.production[i]]
			rows.append({"to_unit": ud.id, "elapsed": e.production_timer if i == 0 else 0, "total": ud.build_ticks,
				"label": "%s%s" % [ud.name, "" if i == 0 else "  (queued)"]})
	var status := "Idle" if rows.is_empty() else ("Training" if not e.production.is_empty() else "Mutating")
	var offers := world.data.mutations_for_building(e.type_id)
	if rows.is_empty() and not offers.is_empty() and e.owner == local_player:
		var names: Array[String] = []
		for m in offers:   # fusions have no from_unit: name their inputs
			names.append(" → ".join(Purpose._mutation(world.data, m)))
		status = "Mutates: " + ", ".join(names)
	_status.text = status
	_set_progress_rows(rows)


func show_resource(e: Entity) -> void:
	chips.visible = false
	_stats.visible = true
	_mana_bar.visible = false
	_extras.visible = false
	var i := ResourceInfo.info(world, e, local_player)
	_name.text = i["name"]
	preload("res_badges.gd").resource(_name_icon, i["kind"])
	_name_icon.visible = true
	_subtitle.text = "Resource node  ·  %s" % ("running low" if i["low"] else "%d%% left" % roundi(i["fraction"] * 100.0))
	_set_hp(i["remaining"], i["max"])
	preload("cost_row.gd").bold_label(_hp_text, "%d / %d" % [i["remaining"], i["max"]])
	if i["gatherers"] == 0:
		_stats.text = "Nobody gathering. Select workers and right-click it to gather."
		_status.text = ""
	else:
		_stats.text = "Gathering: %d worker%s%s   ·   about %d per minute" % [i["gatherers"], "" if i["gatherers"] == 1 else "s",
			"" if i["own_gatherers"] == i["gatherers"] else " (%d yours)" % i["own_gatherers"], roundi(i["per_minute"])]
		_status.text = "Depleted in ~%s" % ResourceInfo.format_eta(i["eta_seconds"])
	_set_progress_rows([])


func _set_hp(hp: int, max_hp: int) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_text.text = "%d / %d" % [hp, max_hp]


func _set_progress_rows(rows: Array) -> void:
	while _progress_box.get_child_count() < rows.size():
		_progress_box.add_child(_make_progress_row())
	for i in _progress_box.get_child_count():
		var row: HBoxContainer = _progress_box.get_child(i)
		row.visible = i < rows.size()
		if i < rows.size():
			var r: Dictionary = rows[i]
			(row.get_child(0) as Label).text = r["label"] if r.has("label") else world.data.units[r["to_unit"]].name
			var bar: ProgressBar = row.get_child(1)
			bar.max_value = r["total"]
			bar.value = r["elapsed"]
			var secs := ceili(float(r["total"] - r["elapsed"]) / World.TICK_RATE)
			(bar.get_child(0) as Label).text = "%ds" % secs


func _make_progress_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.custom_minimum_size.x = 150
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 16)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_centered_label())
	row.add_child(bar)
	return row


## HUD text over the dark frame: a size and a light colour with a thin
## black outline, brighter than the theme's muted labels (contrast).
static func _readable(l: Control, size_: int, color: Color) -> void:
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))


func _centered_label() -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l


func _owner_text(owner_id: int) -> String:
	if owner_id < 0:
		return "Neutral"
	return "You" if owner_id == local_player else "Enemy (Player %d)" % (owner_id + 1)


func _faction_text(faction_id: String) -> String:
	var f: GameData.FactionDef = world.data.factions.get(faction_id)
	return f.name if f != null else faction_id.capitalize()
