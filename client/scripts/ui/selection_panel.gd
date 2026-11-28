## Centre of the bottom HUD: a live 3D portrait of the primary selection, then
## an info column with either its details (WC3: name, level, HP and mana
## with numbers, attributes, damage/armor/speed, status, progress, and for
## heroes buff icons; no item inventory) or, for a group, a grid of
## unit tiles (click = select only that, shift+click = drop).
extends HBoxContainer

const FusionLogic = preload("fusion_logic.gd")
const World = preload("res://sim/world.gd")
const EvolutionText = preload("evolution_logic.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const ModelFactory = preload("res://scripts/model_factory.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const ResourceInfo = preload("res://scripts/resource_info.gd")
const ResourceIcon = preload("resource_icon.gd")
const StatLines = preload("stat_lines.gd")
const Orders = preload("res://scripts/orders.gd")
const CommandButton = preload("command_button.gd")
const UnitInfo = preload("unit_info.gd")

signal tile_clicked(id: int, shift: bool)
## An evolution button was pressed (mutation id): the game arms the pick.
signal evolution_pressed(mutation_id: String)
## A locked evolution was pressed: why it cannot start.
signal evolution_denied(reason: String)

const MAX_TILES := 24
const HP_GREEN := Color("4fd64a")

var world: World
var local_player := 0

var _ids: Array[int] = []
## Active subgroup (Tab); its first unit drives the portrait.
var _active: Array[int] = []
var _portrait_type := ""
var _portrait_owner := -99

var _viewport: SubViewport
var _portrait_pivot: Node3D
var _portrait_camera: Camera3D
var _portrait_frame: PanelContainer
var _details: VBoxContainer
var _name: Label
## Food leaf / mineral crystal glyph left of the name, for resource nodes.
var _name_icon: Control
var _subtitle: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _stats: Label
var _status: Label
## Evolution row under the HP bar and the "Ready to evolve" badge.
var _evo := preload("evolution_badge.gd").new()
var _progress_box: VBoxContainer
var _tiles: GridContainer
var _group_box: VBoxContainer
var _group_title: Label
var _empty_hint: Label
## Right of the portrait: details or group tiles on top, abilities below.
var info_column: VBoxContainer
## Right of the stats: the spell grid (ability_bar.gd docks here) for the
## active subgroup's hero or caster.
var spell_area: VBoxContainer
## Unit stat chips: damage (type, kind), range, DPS, armor (type), regen,
## speed, supply; each with its own tooltip (damage table, armor formula).
var _chips: HFlowContainer
var _chip_labels := {}
var _mana_bar: ProgressBar
var _mana_text: Label
## Buff icons under the stats (no item inventory: loot is not carried).
var _extras: HBoxContainer
## Evolutions (mutations) the selected units can take: one button each
## with cost and time, locked ones greyed with the reason.
var _evolutions: HBoxContainer
var _evo_buttons: Array = []
## Player species (species-only mutations); set by the game.
var species := ""
var _buffs: HBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_build_portrait()
	var info_row := HBoxContainer.new()
	info_row.name = "InfoRow"
	info_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.add_theme_constant_override("separation", 14)
	add_child(info_row)
	info_column = VBoxContainer.new()
	info_column.name = "InfoColumn"
	info_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_column.add_theme_constant_override("separation", 4)
	info_row.add_child(info_column)
	spell_area = VBoxContainer.new()
	spell_area.name = "SpellArea"
	spell_area.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	info_row.add_child(spell_area)
	_build_details()
	_group_box = VBoxContainer.new()
	_group_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_group_box.add_theme_constant_override("separation", 6)
	info_column.add_child(_group_box)
	_group_title = Label.new()
	_group_title.theme_type_variation = &"TitleLabel"
	_group_box.add_child(_group_title)
	_tiles = GridContainer.new()
	_tiles.columns = 12
	_tiles.add_theme_constant_override("h_separation", 4)
	_tiles.add_theme_constant_override("v_separation", 4)
	_group_box.add_child(_tiles)
	_empty_hint = Label.new()
	_empty_hint.theme_type_variation = &"MutedLabel"
	_empty_hint.text = "Nothing selected\nLeft-click or drag to select. Double-click selects all of a type.\nCtrl+1-9 sets a control group, 1-9 recalls it."
	_empty_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readable(_empty_hint, 15, Color("c9b48a"))
	add_child(_empty_hint)
	set_selection([] as Array[int])


func set_selection(ids: Array[int], active: Array[int] = []) -> void:
	_ids = ids.duplicate()
	_active = active.duplicate() if not active.is_empty() else ids.duplicate()
	var multi := _ids.size() > 1
	var any := not _ids.is_empty()
	_portrait_frame.visible = any
	_details.visible = any and not multi
	_group_box.visible = multi
	_empty_hint.visible = not any
	info_column.visible = any
	info_column.get_parent().visible = any
	if multi:
		_rebuild_tiles()
	_update_portrait()
	update_values()


## Per-frame refresh of the numbers (HP, progress, status).
func update_values() -> void:
	if world == null or _ids.is_empty():
		_evolutions.visible = false
		return
	_set_evolutions()
	if _ids.size() > 1:
		_update_tiles()
		return
	var e := world.get_entity(_ids[0])
	if e == null:
		return
	match e.kind:
		Entity.Kind.UNIT:
			_show_unit(e)
		Entity.Kind.BUILDING:
			_show_building(e)
		Entity.Kind.RESOURCE:
			_show_resource(e)


func _process(_delta: float) -> void:
	if _portrait_pivot != null and _portrait_frame.visible:
		_portrait_pivot.rotation.y += _delta * 0.5


# --- Single selection ---

func _show_unit(e: Entity) -> void:
	_name_icon.visible = false
	var d: GameData.UnitDef = world.data.units[e.type_id]
	_name.text = world.evolution.display_name(e)
	_subtitle.text = "%s  ·  %s" % [_owner_text(e.owner), _faction_text(d.faction)]
	var rec = world.heroes.record_of(e)
	if rec != null:
		var next: int = world.heroes.xp_to_next(rec)
		_subtitle.text = "Level %d hero  ·  %s" % [rec.level, "max level" if next < 0 else "XP %d / %d" % [rec.xp, next]]
		var st = world.heroes.stats(e)
		if not st.primary.is_empty():
			# Primary attribute marked with *, as WC3 shows it in gold.
			for a: Array in [["STR", st.str_pts, "str"], ["AGI", st.agi_pts, "agi"], ["INT", st.int_pts, "int"]]:
				_subtitle.text += "   %s %d%s" % [a[0], a[1], "*" if st.primary == a[2] else ""]
	# Current values: hero levels and buffs change them (world / abilities).
	_set_hp(e.hp, world.max_hp(e))
	var parts: Array[String] = []
	var max_mana: int = world.abilities.max_mana(e)
	if max_mana > 0:
		# Workers with an "energy" pool (refills while idle) say so; d.get()
		# keeps this working on data without the field.
		var pool := "Energy" if d.get("energy") == true else "Mana"
		parts.append("%s %d / %d" % [pool, world.abilities.mana(e), max_mana])
	_show_chips(StatLines.unit_stats(world, e), parts)
	_stats.text = "    ".join(StatLines.lines(StatLines.unit_stats(world, e)))
	_stats.visible = false
	_stats.tooltip_text = _unit_tooltip(d)
	_status.text = _unit_status(e)
	_evo.show_for(world, e, local_player)
	_set_mana(e)
	_set_extras(e, rec)
	# A pupa (termite cocoon) shows how long until the adult emerges.
	var rows: Array = []
	if not d.pupa_into.is_empty():
		rows.append({"label": "Metamorphosis", "elapsed": int(world.metamorphosis.elapsed.get(e.id, 0)),
			"total": d.pupa_ticks})
	_set_progress_rows(rows)


## Fills the stat chips from stat_lines (modified values in green / red).
func _show_chips(s: Dictionary, extra: Array[String]) -> void:
	_chips.visible = true
	var dmg_col: String = StatLines.damage_color(s["damage_type"]).to_html(false)
	var arm_col: String = StatLines.armor_color(s["armor_type"]).to_html(false)
	var c: Dictionary = _chip_labels
	c["damage"].visible = s["damage"] > 0
	c["range"].visible = s["damage"] > 0
	c["dps"].visible = s["damage"] > 0
	if s["damage"] > 0:
		c["damage"].text = "Damage %s [color=#%s]%s[/color] (%s)" % [StatLines.modified(s["damage_base"], s["damage"]),
			dmg_col, s["damage_type"], s["attack_kind"]]
		c["damage"].tooltip_text = StatLines.damage_tooltip(world.data, s["damage_type"], s["bonus_vs"])
		c["range"].text = "Range %s" % s["range_text"]
		c["range"].tooltip_text = "Attack reach, edge to edge." if s["attack_kind"] == "melee" else \
			"Fires from %.1f away (edge to edge)." % s["range"]
		c["dps"].text = "DPS %.1f" % s["dps"]
		c["dps"].tooltip_text = "Damage per second before armor: %d every %.2fs." % [s["damage"], s["cooldown"]]
	c["armor"].text = "Armor %s [color=#%s]%s[/color]" % [StatLines.modified(s["armor_base"], s["armor"]), arm_col, s["armor_type"]]
	c["armor"].tooltip_text = StatLines.armor_tooltip(world.data, s["armor_type"], s["armor"])
	c["regen"].visible = s["regen"] > 0.0
	c["regen"].text = "Regen %.1f/s" % s["regen"]
	c["regen"].tooltip_text = "HP restored per second."
	c["speed"].text = "Speed %s" % StatLines.modified(s["speed_base"], s["speed"], "%.1f")
	c["speed"].tooltip_text = "Walking speed (units per second); slows and hastes show in red / green."
	c["supply"].text = "Supply %d" % s["supply"]
	c["supply"].tooltip_text = "Supply this unit uses."
	c["pool"].visible = not extra.is_empty()
	c["pool"].text = "  ".join(extra)
	c["pool"].tooltip_text = "Spent by abilities; refills over time."


func _show_building(e: Entity) -> void:
	_evo.hide_all()
	_name_icon.visible = false
	_chips.visible = false
	_stats.visible = true
	_mana_bar.visible = false
	_extras.visible = false
	var d: GameData.BuildingDef = world.data.buildings[e.type_id]
	_name.text = d.name
	_subtitle.text = "%s  ·  %s" % [_owner_text(e.owner), _faction_text(d.faction)]
	_set_hp(e.hp, d.hp)
	var parts: Array[String] = ["Armor %d" % d.armor]
	if d.supply > 0:
		parts.append("Supply +%d" % d.supply)
	if d.is_dropoff():
		parts.append("Resource drop-off")
	_stats.text = "     ".join(parts)
	if e.constructing:
		var pct := 100 * e.build_progress / maxi(e.build_total, 1)
		var crew: Dictionary = preload("health_bars.gd").crew_text(world, e)
		_status.text = "Under construction  %d%%  ·  %s" % [pct, crew["text"]]
		if crew["short"]:
			_status.text = "Under construction  %d%%  ·  %s: right-click it with more workers" % [pct, crew["text"]]
		_set_progress_rows([{"label": "Constructing", "elapsed": e.build_progress, "total": e.build_total}])
		return
	var rows: Array[Dictionary] = []
	if e.owner == local_player:
		rows = world.mutations_in(e.id)
		for i in e.production.size():
			var ud: GameData.UnitDef = world.data.units[e.production[i]]
			rows.append({"to_unit": ud.id, "elapsed": e.production_timer if i == 0 else 0, "total": ud.build_ticks,
				"label": "%s%s" % [ud.name, "" if i == 0 else "  (queued)"]})
	_status.text = "Idle" if rows.is_empty() else ("Training" if not e.production.is_empty() else "Mutating")
	var offers := world.data.mutations_for_building(e.type_id)
	if rows.is_empty() and not offers.is_empty() and e.owner == local_player:
		var names: Array[String] = []
		for m in offers:
			names.append("%s → %s" % [world.data.units[m.from_unit].name, world.data.units[m.to_unit].name])
		_status.text = "Mutates: " + ", ".join(names)
	_set_progress_rows(rows)


func _show_resource(e: Entity) -> void:
	_evo.hide_all()
	_chips.visible = false
	_stats.visible = true
	_mana_bar.visible = false
	_extras.visible = false
	var i := ResourceInfo.info(world, e, local_player)
	_name.text = i["name"]
	_name_icon.kind = i["kind"] if i["kind"] in ["food", "minerals"] else "minerals"
	_name_icon.visible = true
	_subtitle.text = "Resource node  ·  %s" % ("running low" if i["low"] else "%d%% left" % roundi(i["fraction"] * 100.0))
	_set_hp(i["remaining"], i["max"])
	_hp_text.text = "%d / %d" % [i["remaining"], i["max"]]
	if i["gatherers"] == 0:
		_stats.text = "Nobody gathering. Select workers and right-click it to gather."
		_status.text = ""
	else:
		_stats.text = "Gathering: %d worker%s%s   ·   about %d per minute" % [i["gatherers"], "" if i["gatherers"] == 1 else "s",
			"" if i["own_gatherers"] == i["gatherers"] else " (%d yours)" % i["own_gatherers"], roundi(i["per_minute"])]
		_status.text = "Depleted in ~%s" % ResourceInfo.format_eta(i["eta_seconds"])
	_set_progress_rows([])


func _set_mana(e: Entity) -> void:
	var max_mana: int = world.abilities.max_mana(e)
	_mana_bar.visible = max_mana > 0
	if max_mana > 0:
		_mana_bar.max_value = max_mana
		_mana_bar.value = world.abilities.mana(e)
		_mana_text.text = "%d / %d" % [world.abilities.mana(e), max_mana]


## The evolutions (mutations) the active subgroup can take, as buttons with
## cost and time; locked ones greyed with their reason in the tooltip.
## Rebuilt only when the options or their state change.
var _evos_key := ""


func _set_evolutions() -> void:
	var units := Orders.own_units(world, local_player, _active, true)
	var opts: Array[Dictionary] = Orders.mutation_options(world, local_player, units, species) if not units.is_empty() \
		else ([] as Array[Dictionary])
	var key := ""
	for o in opts:
		key += "%s%d%d|" % [o["mutation"].id, int(o["available"]), int(o["affordable"])]
	if key == _evos_key:
		return
	_evos_key = key
	_evolutions.visible = not opts.is_empty()
	for b in _evo_buttons:
		b.queue_free()
	_evo_buttons.clear()
	for o in opts:
		var m: GameData.MutationDef = o["mutation"]
		var from_d: GameData.UnitDef = world.data.units[m.from_unit]
		var to_d: GameData.UnitDef = world.data.units[m.to_unit]
		var bname: String = world.data.buildings[m.building].name
		var why := ""
		if not o["available"]:
			why = "Requires a finished %s" % bname
		elif not o["affordable"]:
			var short := PackedStringArray()
			for r: String in m.cost:
				if world.players[local_player].get(r, 0) < m.cost[r]:
					short.append(r)
			why = "Not enough %s" % " and ".join(short)
		var b := CommandButton.new()
		b.custom_minimum_size = Vector2(46, 46)
		b.configure(CommandButton.Icon.UNIT, to_d.name.split(" ")[0], "", "mutate", m.id, _initials(to_d.name))
		b.cost = m.cost
		b.tip = {"title": "Evolve into %s" % to_d.name, "cost": m.cost, "supply": to_d.supply - from_d.supply,
			"time": UnitInfo.secs(m.ticks), "why": why, "lines": [
			FusionLogic.needs_label(world.data, m), "%s → %s in the %s" % [from_d.name, to_d.name, bname], UnitInfo.description(to_d),
			"Change: " + UnitInfo.diff_line(from_d, to_d)].filter(func(l: String) -> bool: return not l.is_empty())}
		b.tooltip_text = b.plain_tip()
		b.disabled = not why.is_empty()
		b.set_meta("why_not", why)
		b.pressed.connect(func() -> void: evolution_pressed.emit(m.id))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if b.disabled and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				evolution_denied.emit(why))
		_evolutions.add_child(b)
		_evo_buttons.append(b)


## Active buffs as small icons with their time left (no item inventory:
## loot is picked up, not carried).
func _set_extras(e: Entity, _rec) -> void:
	var buffs: Array = world.abilities.buffs_of(e)
	while _buffs.get_child_count() < buffs.size():
		var icon := Label.new()
		icon.custom_minimum_size = Vector2(24, 24)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.add_theme_font_size_override("font_size", 11)
		var bg := StyleBoxFlat.new()
		bg.set_corner_radius_all(3)
		icon.add_theme_stylebox_override("normal", bg)
		_buffs.add_child(icon)
	for i in _buffs.get_child_count():
		var icon: Label = _buffs.get_child(i)
		icon.visible = i < buffs.size()
		if i >= buffs.size():
			continue
		var b = buffs[i]
		var a: GameData.AbilityDef = world.data.abilities.get(b.ability_id)
		var aname: String = a.name if a != null else b.ability_id
		icon.text = aname.left(2).to_upper()
		var harmful: bool = b.type in ["dot", "stun", "root"] or b.mul_delta < 0
		(icon.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Color("8a2a1a") if harmful else Color("2a6a2a")
		var left := "" if b.ticks_left < 0 else "  (%ds)" % ceili(float(b.ticks_left) / World.TICK_RATE)
		icon.tooltip_text = "%s%s\n%s" % [aname, left, a.description if a != null else b.type]
	_extras.visible = not buffs.is_empty()


## Full stats and the data description for hovering the stats line.
func _unit_tooltip(d: GameData.UnitDef) -> String:
	var UnitInfo = preload("unit_info.gd")
	var lines: Array[String] = [d.name]
	for l in [UnitInfo.description(d), UnitInfo.tooltip_line(d), UnitInfo.stats_line(d)]:
		if not l.is_empty():
			lines.append(l)
	return "\n".join(lines)


func _unit_status(e: Entity) -> String:
	match e.order:
		Entity.Order.MOVE:
			return "Moving"
		Entity.Order.GATHER:
			var node := world.get_entity(e.target_id)
			var kind := node.resource_kind if node != null else "resources"
			match e.gather_phase:
				Entity.GatherPhase.HARVEST:
					return "Harvesting %s" % kind
				Entity.GatherPhase.TO_DROPOFF:
					return "Returning %d %s" % [e.carry_amount, e.carry_resource]
			return "Going to gather %s" % kind
		Entity.Order.MUTATE:
			if e.mutation_waiting_door:
				return "Waiting for a free slot"
			var to: String = e.mutation_to if not e.mutation_to.is_empty() else e.type_id
			return "Walking in to evolve into %s" % world.data.units[to].name
	return "Idle" if e.carry_amount == 0 else "Idle, carrying %d %s" % [e.carry_amount, e.carry_resource]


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


# --- Multi selection ---

func _rebuild_tiles() -> void:
	for c in _tiles.get_children():
		c.queue_free()
	for i in mini(_ids.size(), MAX_TILES):
		var id := _ids[i]
		var e := world.get_entity(id)
		if e == null:
			continue
		var tile := Button.new()
		tile.theme_type_variation = &"TileButton"
		tile.custom_minimum_size = Vector2(46, 46)
		tile.focus_mode = Control.FOCUS_NONE
		tile.tooltip_text = _display_name(e)
		tile.set_meta("id", id)
		tile.gui_input.connect(_on_tile_input.bind(id))
		tile.draw.connect(_draw_tile.bind(tile))
		_tiles.add_child(tile)


func _update_tiles() -> void:
	# "5 Worker Ants · 2 Soldier Ants   (Tab: Worker Ant)"
	var counts := {}
	var order: Array[String] = []
	for id in _ids:
		var e := world.get_entity(id)
		if e == null:
			continue
		var n := _display_name(e)
		if not counts.has(n):
			counts[n] = 0
			order.append(n)
		counts[n] += 1
	var parts: Array[String] = []
	for n in order:
		parts.append("%d %s" % [counts[n], n if counts[n] == 1 else n + "s"])
	var title := "  ·  ".join(parts)
	if order.size() > 1 and not _active.is_empty() and world.get_entity(_active[0]) != null:
		title += "      Tab: %s" % _display_name(world.get_entity(_active[0]))
	_group_title.text = title
	for t in _tiles.get_children():
		(t as Control).queue_redraw()


func _draw_tile(tile: Button) -> void:
	var e := world.get_entity(tile.get_meta("id"))
	if e == null:
		return
	var col := EntityViews.player_color(e.owner)
	var font := tile.get_theme_default_font()
	tile.draw_circle(tile.size / 2.0 - Vector2(0, 4), 13.0, col.darkened(0.2))
	tile.draw_string(font, Vector2(0, tile.size.y / 2.0 + 1), _initials(_display_name(e)),
		HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, 13, Color("f2dcae"))
	var max_hp := _max_hp(e)
	var frac := float(e.hp) / max_hp
	var r := Rect2(5, tile.size.y - 9, tile.size.x - 10, 4)
	tile.draw_rect(r, Color(0, 0, 0, 0.7))
	tile.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), HP_GREEN if frac > 0.6 else Color("e8c63a"))
	if _active.has(e.id):
		tile.draw_rect(Rect2(Vector2(1, 1), tile.size - Vector2(2, 2)), Color("e8a33a"), false, 2.0)


func _on_tile_input(event: InputEvent, id: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tile_clicked.emit(id, event.shift_pressed)


# --- Portrait ---

func _update_portrait() -> void:
	if world == null or _active.is_empty():
		return
	var e := world.get_entity(_active[0])
	if e == null or (e.type_id == _portrait_type and e.owner == _portrait_owner):
		return
	_portrait_type = e.type_id
	_portrait_owner = e.owner
	_portrait_frame.tooltip_text = _portrait_tip(e)
	for c in _portrait_pivot.get_children():
		c.queue_free()
	var category := ModelFactory.Category.RESOURCE
	var worker := false
	if e.kind == Entity.Kind.UNIT:
		category = ModelFactory.Category.UNIT
		worker = world.data.units[e.type_id].has_tag(GameData.TAG_WORKER)
	elif e.kind == Entity.Kind.BUILDING:
		category = ModelFactory.Category.BUILDING
	var radius := Fixed.to_float(e.radius)
	var model := ModelFactory.create(e.type_id, category, EntityViews.player_color(e.owner), radius, worker)
	_portrait_pivot.add_child(model)
	# Frame the whole bounding box: insects are long, not tall.
	var aabb := ModelFactory.model_aabb(model)
	var extent := maxf(maxf(aabb.size.x, aabb.size.z), maxf(aabb.size.y, radius * 2.0))
	var centre := aabb.get_center()
	_portrait_camera.position = centre + Vector3(extent * 0.55, extent * 0.55, extent * 1.6)
	_portrait_camera.look_at(centre)


## Hovering the portrait explains what is selected (text from data).
func _portrait_tip(e: Entity) -> String:
	var UnitInfo = preload("unit_info.gd")
	var ResourceInfoS = preload("res://scripts/resource_info.gd")
	match e.kind:
		Entity.Kind.UNIT:
			return _unit_tooltip(world.data.units[e.type_id])
		Entity.Kind.BUILDING:
			var b: GameData.BuildingDef = world.data.buildings[e.type_id]
			return "\n".join([b.name, UnitInfo.description(b), UnitInfo.tooltip_line(b)].filter(func(l: String) -> bool: return not l.is_empty()))
	return "%s\nWorkers gather it and carry it to a drop-off. Right-click it with workers selected." % ResourceInfoS.display_name(e.resource_kind)


func _build_portrait() -> void:
	_portrait_frame = PanelContainer.new()
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_PASS
	_portrait_frame.theme_type_variation = &"InsetPanel"
	add_child(_portrait_frame)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(170, 190)
	_portrait_frame.add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(_viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("120d08")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("6b5536")
	env.environment.ambient_light_energy = 0.8
	_viewport.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 35, 0)
	key.light_energy = 1.4
	_viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_color = Color("ffb347")
	rim.light_energy = 0.9
	_viewport.add_child(rim)
	_portrait_pivot = Node3D.new()
	_viewport.add_child(_portrait_pivot)
	_portrait_camera = Camera3D.new()
	_portrait_camera.fov = 32
	_portrait_camera.current = true
	_viewport.add_child(_portrait_camera)


## hud_layout.gd: the portrait fills the centre frame's inner height.
func fit_height(h: float) -> void:
	var sb := _portrait_frame.get_theme_stylebox("panel")
	var ph := h - (sb.get_minimum_size().y if sb != null else 0.0)
	(_portrait_frame.get_child(0) as Control).custom_minimum_size = Vector2(roundf(ph * 0.9), ph)


# --- Details ---

func _build_details() -> void:
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 3)
	info_column.add_child(_details)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	_details.add_child(name_row)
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
	_subtitle.custom_minimum_size.x = 240
	_readable(_subtitle, 15, Color("d6c29c"))
	_details.add_child(_subtitle)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(260, 20)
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
	_details.add_child(hp_row)
	hp_row.add_child(_hp_bar)
	_status = Label.new()
	_status.theme_type_variation = &"ValueLabel"
	_status.add_theme_color_override("font_color", Color("e8a33a"))
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.clip_text = true
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(_status)
	_evo.build(_details, hp_row, name_row)
	_mana_bar = ProgressBar.new()
	_mana_bar.show_percentage = false
	_mana_bar.custom_minimum_size = Vector2(260, 14)
	_mana_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var mana_fill := StyleBoxFlat.new()
	mana_fill.bg_color = Color("3a6fd8")
	mana_fill.set_corner_radius_all(3)
	_mana_bar.add_theme_stylebox_override("fill", mana_fill)
	_mana_text = _centered_label()
	_mana_text.add_theme_font_size_override("font_size", 11)
	_mana_bar.add_child(_mana_text)
	_details.add_child(_mana_bar)
	_chips = HFlowContainer.new()
	_chips.name = "StatChips"
	_chips.add_theme_constant_override("h_separation", 6)
	_chips.add_theme_constant_override("v_separation", 2)
	_details.add_child(_chips)
	for key in ["damage", "range", "dps", "armor", "regen", "speed", "supply", "pool"]:
		var chip := RichTextLabel.new()
		chip.name = key.capitalize() + "Chip"
		chip.bbcode_enabled = true
		chip.fit_content = true
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
		chip.scroll_active = false
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_theme_font_size_override("normal_font_size", 14)
		chip.add_theme_color_override("default_color", Color("efe2c4"))
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.35)
		bg.set_corner_radius_all(3)
		bg.content_margin_left = 5
		bg.content_margin_right = 5
		chip.add_theme_stylebox_override("normal", bg)
		_chips.add_child(chip)
		_chip_labels[key] = chip
	_stats = Label.new()
	_stats.mouse_filter = Control.MOUSE_FILTER_PASS
	# Long stat lines wrap instead of widening the HUD past the screen.
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.custom_minimum_size.x = 240
	_readable(_stats, 15, Color("efe2c4"))
	_details.add_child(_stats)
	_extras = HBoxContainer.new()
	_extras.add_theme_constant_override("separation", 16)
	_details.add_child(_extras)
	_evolutions = HBoxContainer.new()
	_evolutions.name = "Evolutions"
	_evolutions.add_theme_constant_override("separation", 4)
	_evolutions.visible = false
	info_column.add_child(_evolutions)
	var evo_label := Label.new()
	evo_label.text = "Evolve"
	evo_label.theme_type_variation = &"MutedLabel"
	evo_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_evolutions.add_child(evo_label)
	_buffs = HBoxContainer.new()
	_buffs.name = "Buffs"
	_buffs.add_theme_constant_override("separation", 3)
	_buffs.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_extras.add_child(_buffs)
	_progress_box = VBoxContainer.new()
	_details.add_child(_progress_box)


## HUD text over the dark frame: a size and a light colour with a thin
## black outline, brighter than the theme's muted labels (contrast).
static func _readable(l: Control, size: int, color: Color) -> void:
	l.add_theme_font_size_override("font_size", size)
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


func _display_name(e: Entity) -> String:
	match e.kind:
		Entity.Kind.UNIT:
			return world.data.units[e.type_id].name
		Entity.Kind.BUILDING:
			return world.data.buildings[e.type_id].name
	return e.resource_kind.capitalize()


func _max_hp(e: Entity) -> int:
	if e.kind == Entity.Kind.RESOURCE:
		return 1
	return world.max_hp(e)


func _owner_text(owner: int) -> String:
	if owner < 0:
		return "Neutral"
	return "You" if owner == local_player else "Enemy (Player %d)" % (owner + 1)


func _faction_text(faction_id: String) -> String:
	var f: GameData.FactionDef = world.data.factions.get(faction_id)
	return f.name if f != null else faction_id.capitalize()


static func _initials(name: String) -> String:
	var out := ""
	for w in name.split(" ", false):
		out += w[0]
	return out.substr(0, 2).to_upper()
