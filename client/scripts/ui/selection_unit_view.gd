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
	v._name.text = v.world.evolution.display_name(e) + v.name_suffix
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


## Fills the stat chips from stat_lines (modified values in green / red);
## a group (v.group_ids) gets "lo-hi" ranges where its units differ. Each
## chip is assigned once and only when its text changes, and rows show by
## the unit type's base values, so a buff never re-lays the grid out.
static func show_chips(v, s: Dictionary, extra: Array[String]) -> void:
	if not v.chips.visible:
		v.chips.visible = true
	var dmg_col: String = StatLines.damage_color(s["damage_type"]).to_html(false)
	var arm_col: String = StatLines.armor_color(s["armor_type"]).to_html(false)
	var armed: bool = s["damage_base"] > 0
	var t := {
		"damage": "%s [color=#%s]%s[/color] (%s)" % [StatLines.modified(s["damage_base"], s["damage"]),
			dmg_col, s["damage_type"], s["attack_kind"]] if armed else "",
		"range": "%s" % s["range_text"], "dps": "%.1f DPS" % s["dps"],
		"armor": "%s [color=#%s]%s[/color]" % [StatLines.modified(s["armor_base"], s["armor"]), arm_col, s["armor_type"]],
		"regen": "+%.1f/s" % s["regen"], "speed": "%s" % StatLines.modified(s["speed_base"], s["speed"], "%.1f"),
		"supply": "[b][color=#ffcf5a]%s[/color][/b]" % ("-%d" % s["supply"] if s["supply"] > 0 else "0"),
		"pool": "  ".join(extra)}
	t.merge(ranges(v, v.group_ids), true)
	var tips := {"damage": StatLines.damage_tooltip(v.world.data, s["damage_type"], s["bonus_vs"]) if armed else "",
		"range": "Attack reach, edge to edge." if s["attack_kind"] == "melee" else "Fires from %.1f away (edge to edge)." % s["range"],
		"dps": "Damage per second before armor: %d every %.2fs." % [s["damage"], s["cooldown"]],
		"armor": StatLines.armor_tooltip(v.world.data, s["armor_type"], s["armor"]), "regen": "HP restored per second.",
		"speed": "Walking speed (units per second); slows and hastes show in red / green.",
		"supply": "Supply this unit uses.", "pool": "Spent by abilities; refills over time."}
	var shown := {"damage": armed, "range": armed, "dps": armed, "regen": s["regen"] > 0.0, "pool": not extra.is_empty()}
	for key: String in v._chip_labels:
		var chip: RichTextLabel = v._chip_labels[key]
		if chip.text != t[key]:
			chip.text = t[key]
		if chip.tooltip_text != tips[key]:
			chip.tooltip_text = tips[key]
		var on: bool = shown.get(key, true)
		if v._chip_rows[key].visible != on:
			v._chip_rows[key].visible = on
			chip.visible = on


## A group's chip texts where its units differ ("6-12", "Melee-6.0"); {}
## for one unit. A shared value keeps the focused unit's text.
static func ranges(v, ids: Array[int]) -> Dictionary:
	var all: Array[Dictionary] = []
	for id in ids:
		var e: Entity = v.world.get_entity(id)
		if e != null and e.is_unit():
			all.append(StatLines.unit_stats(v.world, e))
	var out := {}
	if all.size() < 2:
		return out
	var dmg := _span(all, "damage", "%d")
	if not dmg.is_empty():
		var kinds := _span(all, "attack_kind", "%s")
		out["damage"] = "%s (%s)" % [dmg, kinds if not kinds.is_empty() else all[0]["attack_kind"]]
	for k: Array in [["dps", "%.1f", "", " DPS"], ["armor", "%d", "", ""], ["speed", "%.1f", "", ""],
			["supply", "%d", "[b][color=#ffcf5a]-", "[/color][/b]"]]:
		var span := _span(all, k[0], k[1])
		if not span.is_empty():
			out[k[0]] = k[2] + span + k[3]
	var ranged := all.filter(func(s: Dictionary) -> bool: return s["attack_kind"] == "ranged")
	if not ranged.is_empty() and ranged.size() < all.size():
		out["range"] = "Melee-%s" % _span(ranged, "range", "%.1f", true)
	elif ranged.size() > 1 and not _span(ranged, "range", "%.1f").is_empty():
		out["range"] = _span(ranged, "range", "%.1f")
	return out


## "lo-hi" when `key` differs over `all` ("" when every unit shares it);
## `always` gives the lone value too. Strings: "a/b".
static func _span(all: Array, key: String, fmt: String, always := false) -> String:
	var vals := all.map(func(s: Dictionary) -> Variant: return s[key])
	if vals[0] is String:
		var u: Array = []
		for x in vals:
			if not u.has(x):
				u.append(x)
		return "/".join(u) if u.size() > 1 or always else ""
	var lo: float = vals.min()
	var hi: float = vals.max()
	if is_equal_approx(lo, hi):
		return fmt % lo if always else ""
	return "%s-%s" % [fmt % lo, fmt % hi]


static func set_mana(v, e: Entity) -> void:
	var max_mana: int = v.world.abilities.max_mana(e)
	v._mana_bar.visible = max_mana > 0
	if max_mana > 0:
		v._mana_bar.max_value = max_mana
		v._mana_bar.value = v.world.abilities.mana(e)
		v._mana_text.text = "%d / %d" % [v.world.abilities.mana(e), max_mana]


## Active buffs and debuffs in the fixed strip (buff_strip.gd: icons with
## their time left; no item inventory: loot is picked up, not carried).
static func set_extras(v, e: Entity, _rec) -> void:
	if not v._extras.visible:
		v._extras.visible = true
	v._extras.show_buffs(v.world.abilities.buffs_of(e), v.world.data.abilities, World.TICK_RATE)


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
