## Unit details for the centre panel (selection_details.gd): name and hero
## line, HP and mana, stat chips, status, buffs and metamorphosis progress.
## Static functions over the details node `v`, which owns the widgets.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const StatLines = preload("stat_lines.gd")


static func show_unit(v, e: Entity) -> void:
	preload("res_badges.gd").hide(v._name_icon)
	var d: GameData.UnitDef = v.world.data.units[e.type_id]
	v._name.text = v.world.evolution.display_name(e)
	# Built locally, assigned once: a text that flips mid-frame re-sorts the HUD.
	var sub := "%s  ·  %s" % [v._owner_text(e.owner), v._faction_text(d.faction)]
	var rec = v.world.heroes.record_of(e)
	if rec != null:
		var next: int = v.world.heroes.xp_to_next(rec)
		var role: String = preload("hero_role_badge.gd").label(v.world.data.heroes[rec.type_id].role)
		sub = "Level %d %s hero  ·  %s" % [rec.level, role.to_lower(), "max level" if next < 0 else "XP %d / %d" % [rec.xp, next]]
		var wait: String = v.world.heroes.waiting_form(rec)
		if not wait.is_empty():
			sub += "  ·  " + wait
		var st = v.world.heroes.stats(e)
		if not st.primary.is_empty():
			# Primary attribute marked with *, as WC3 shows it in gold.
			for a: Array in [["STR", st.str_pts, "str"], ["AGI", st.agi_pts, "agi"], ["INT", st.int_pts, "int"]]:
				sub += "   %s %d%s" % [a[0], a[1], "*" if st.primary == a[2] else ""]
	v._subtitle.text = sub
	# Current values: hero levels and buffs change them (world / abilities).
	v._set_hp(e.hp, v.world.max_hp(e))
	var parts: Array[String] = []
	var max_mana: int = v.world.abilities.max_mana(e)
	if max_mana > 0:
		# Workers with an "energy" pool (refills while idle) say so; d.get()
		# keeps this working on data without the field.
		var pool := "Energy" if d.get("energy") == true else "Mana"
		parts.append("%s %d / %d" % [pool, v.world.abilities.mana(e), max_mana])
	show_chips(v, StatLines.unit_stats(v.world, e), parts)
	v._stats.text = "    ".join(StatLines.lines(StatLines.unit_stats(v.world, e)))
	v._stats.visible = false
	v._stats.tooltip_text = unit_tooltip(v, d)
	v._status.text = unit_status(v, e)
	set_mana(v, e)
	set_extras(v, e, rec)
	# A pupa (termite cocoon) shows how long until the adult emerges.
	var rows: Array = []
	if not d.pupa_into.is_empty():
		rows.append({"label": "Metamorphosis", "elapsed": int(v.world.metamorphosis.elapsed.get(e.id, 0)),
			"total": d.pupa_ticks})
	v._set_progress_rows(rows)


## Fills the stat chips from stat_lines (modified values in green / red).
static func show_chips(v, s: Dictionary, extra: Array[String]) -> void:
	v.chips.visible = true
	var dmg_col: String = StatLines.damage_color(s["damage_type"]).to_html(false)
	var arm_col: String = StatLines.armor_color(s["armor_type"]).to_html(false)
	var c: Dictionary = v._chip_labels
	c["damage"].visible = s["damage"] > 0
	c["range"].visible = s["damage"] > 0
	c["dps"].visible = s["damage"] > 0
	if s["damage"] > 0:
		c["damage"].text = "%s [color=#%s]%s[/color] (%s)" % [StatLines.modified(s["damage_base"], s["damage"]),
			dmg_col, s["damage_type"], s["attack_kind"]]
		c["damage"].tooltip_text = StatLines.damage_tooltip(v.world.data, s["damage_type"], s["bonus_vs"])
		c["range"].text = "%s" % s["range_text"]
		c["range"].tooltip_text = "Attack reach, edge to edge." if s["attack_kind"] == "melee" else \
			"Fires from %.1f away (edge to edge)." % s["range"]
		c["dps"].text = "%.1f DPS" % s["dps"]
		c["dps"].tooltip_text = "Damage per second before armor: %d every %.2fs." % [s["damage"], s["cooldown"]]
	c["armor"].text = "%s [color=#%s]%s[/color]" % [StatLines.modified(s["armor_base"], s["armor"]), arm_col, s["armor_type"]]
	c["armor"].tooltip_text = StatLines.armor_tooltip(v.world.data, s["armor_type"], s["armor"])
	c["regen"].visible = s["regen"] > 0.0
	c["regen"].text = "+%.1f/s" % s["regen"]
	c["regen"].tooltip_text = "HP restored per second."
	c["speed"].text = "%s" % StatLines.modified(s["speed_base"], s["speed"], "%.1f")
	c["speed"].tooltip_text = "Walking speed (units per second); slows and hastes show in red / green."
	c["supply"].text = "[b][color=#ffcf5a]%s[/color][/b]" % ("-%d" % s["supply"] if s["supply"] > 0 else "0")
	c["supply"].tooltip_text = "Supply this unit uses."
	c["pool"].visible = not extra.is_empty()
	c["pool"].text = "  ".join(extra)
	c["pool"].tooltip_text = "Spent by abilities; refills over time."
	for key in v._chip_rows:
		v._chip_rows[key].visible = v._chip_labels[key].visible


static func set_mana(v, e: Entity) -> void:
	var max_mana: int = v.world.abilities.max_mana(e)
	v._mana_bar.visible = max_mana > 0
	if max_mana > 0:
		v._mana_bar.max_value = max_mana
		v._mana_bar.value = v.world.abilities.mana(e)
		v._mana_text.text = "%d / %d" % [v.world.abilities.mana(e), max_mana]


## Active buffs as small icons with their time left (no item inventory:
## loot is picked up, not carried).
static func set_extras(v, e: Entity, _rec) -> void:
	var buffs: Array = v.world.abilities.buffs_of(e)
	while v._buffs.get_child_count() < buffs.size():
		var icon := Label.new()
		icon.custom_minimum_size = Vector2(24, 24)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.add_theme_font_size_override("font_size", 11)
		var bg := StyleBoxFlat.new()
		bg.set_corner_radius_all(3)
		icon.add_theme_stylebox_override("normal", bg)
		v._buffs.add_child(icon)
	for i in v._buffs.get_child_count():
		var icon: Label = v._buffs.get_child(i)
		icon.visible = i < buffs.size()
		if i >= buffs.size():
			continue
		var b = buffs[i]
		var a: GameData.AbilityDef = v.world.data.abilities.get(b.ability_id)
		var aname: String = a.name if a != null else b.ability_id
		icon.text = aname.left(2).to_upper()
		var harmful: bool = b.type in ["dot", "stun", "root"] or b.mul_delta < 0
		(icon.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Color("8a2a1a") if harmful else Color("2a6a2a")
		var left := "" if b.ticks_left < 0 else "  (%ds)" % ceili(float(b.ticks_left) / World.TICK_RATE)
		icon.tooltip_text = "%s%s\n%s" % [aname, left, a.description if a != null else b.type]
	v._extras.visible = not buffs.is_empty()


## Full stats and the data description for hovering the stats line.
static func unit_tooltip(_v, d: GameData.UnitDef) -> String:
	var UnitInfo = preload("unit_info.gd")
	var lines: Array[String] = [d.name]
	for l in [UnitInfo.description(d), UnitInfo.tooltip_line(d), UnitInfo.stats_line(d)]:
		if not l.is_empty():
			lines.append(l)
	return "\n".join(lines)


static func unit_status(v, e: Entity) -> String:
	match e.order:
		Entity.Order.MOVE:
			return "Moving"
		Entity.Order.GATHER:
			var node: Entity = v.world.get_entity(e.target_id)
			var kind: String = node.resource_kind if node != null else "resources"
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
			return "Walking in to evolve into %s" % v.world.data.units[to].name
	return "Idle" if e.carry_amount == 0 else "Idle, carrying %d %s" % [e.carry_amount, e.carry_resource]
