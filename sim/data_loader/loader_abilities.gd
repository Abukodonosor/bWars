## DataLoader layer 2 (extends loader_units.gd): abilities, their effects
## and heroes.
extends "loader_units.gd"


static func _add_ability(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.abilities.has(id):
		data.errors.append("%s: duplicate ability id '%s'" % [path, id])
		return
	var a := GameData.AbilityDef.new()
	a.id = id
	a.name = str(d.get("name", id))
	a.description = str(d.get("description", ""))
	a.tooltip = str(d.get("tooltip", ""))
	a.kind = str(d.get("kind", "target"))
	if not ["target", "aura", "passive"].has(a.kind):
		data.errors.append("%s: kind must be target, aura or passive" % path)
	a.target = str(d.get("target", "self" if a.kind == "target" else ""))
	if a.kind == "target" and not ["unit", "point", "self"].has(a.target):
		data.errors.append("%s: target must be unit, point or self" % path)
	a.target_filter = _str_list(d.get("target_filter", []))
	a.trigger = str(d.get("trigger", ""))
	a.toggle = bool(d.get("toggle", false))
	a.ultimate = bool(d.get("ultimate", false))
	a.autocast = bool(d.get("autocast", false))
	a.autocast_threshold_pct = int(_num(d, "autocast_threshold", 75.0, path, data))
	a.hotkey = str(d.get("hotkey", "")).to_upper()
	a.ignites = bool(d.get("ignites", false))
	a.cast_from_carrier = bool(d.get("cast_from_carrier", false))
	a.max_level = maxi(1, int(_num(d, "max_level", 1.0, path, data)))
	a.cooldown_ticks = _ticks(_num(d, "cooldown", 0.0, path, data))
	a.cooldown_per_level_ticks = int(roundf(_snum(d, "cooldown_per_level", 0.0, path, data) * Fixed.TICK_RATE))
	a.mana = int(_num(d, "mana", 0.0, path, data))
	a.mana_per_level = int(_snum(d, "mana_per_level", 0.0, path, data))
	a.cost = _cost(d.get("cost", {}), path, data)
	a.range = Fixed.from_float(_num(d, "range", 0.0, path, data))
	a.radius = Fixed.from_float(_num(d, "radius", 0.0, path, data))
	a.cast_ticks = _ticks(_num(d, "cast_time", 0.0, path, data))
	a.channel_ticks = _ticks(_num(d, "channel_time", 0.0, path, data))
	a.channel_interval_ticks = maxi(1, _ticks(_num(d, "channel_interval", 1.0, path, data)))
	var default_duration := _num(d, "duration", 0.0, path, data)
	var effects: Variant = d.get("effects", [])
	if not effects is Array or (effects as Array).is_empty():
		data.errors.append("%s: ability needs at least one effect" % path)
		effects = []
	for raw: Variant in effects:
		if not raw is Dictionary:
			data.errors.append("%s: effects must be objects" % path)
			continue
		a.effects.append(_effect(raw, a, default_duration, path, data))
	data.abilities[id] = a


static func _effect(e: Dictionary, a: GameData.AbilityDef, default_duration: float, path: String,
		data: GameData) -> GameData.EffectDef:
	var f := GameData.EffectDef.new()
	f.type = str(e.get("type", ""))
	if not EFFECT_TYPES.has(f.type):
		data.errors.append("%s: unknown effect type '%s'" % [path, f.type])
	var fallback_affects := "enemy"
	if a.target_filter.has("ally") or f.type in ["heal", "mana"]:
		fallback_affects = "ally"
	if f.type in ["summon", "spawn_eggs", "dash", "burrow"]:
		fallback_affects = "self"
	f.affects = str(e.get("affects", fallback_affects))
	if not ["enemy", "ally", "self", "any"].has(f.affects):
		data.errors.append("%s: effect affects must be enemy, ally, self or any" % path)
	# No friendly fire unless the data asks for it: a harmful effect on "any"
	# hits enemies only, unless the effect says "friendly_fire": true.
	if f.affects == "any" and f.type in HARMFUL_EFFECTS and not bool(e.get("friendly_fire", false)):
		f.affects = "enemy"
	f.amount = int(roundf(_snum(e, "amount", 0.0, path, data)))
	f.amount_per_level = int(roundf(_snum(e, "amount_per_level", 0.0, path, data)))
	f.stat = str(e.get("stat", ""))
	if f.type == "stat_mod" and not ["damage", "armor", "speed", "attack_speed", "hp_regen", "mana_regen", "gather", "build"].has(f.stat):
		data.errors.append("%s: stat_mod stat '%s' is not supported" % [path, f.stat])
	f.mul_pct = int(roundf(_snum(e, "mul", 1.0, path, data) * 100.0))
	f.mul_per_level_pct = int(roundf(_snum(e, "mul_per_level", 0.0, path, data) * 100.0))
	f.add_milli = int(roundf(_snum(e, "add", 0.0, path, data) * 1000.0))
	f.add_per_level_milli = int(roundf(_snum(e, "add_per_level", 0.0, path, data) * 1000.0))
	# Damage and heal over time share the per-tick fields ("dps" / "hps" in data).
	var rate_key := "hps" if f.type in ["hot", "heal_zone"] else "dps"
	f.dps_milli_per_tick = _per_tick_milli(_snum(e, rate_key, 0.0, path, data))
	f.dps_per_level_milli_per_tick = _per_tick_milli(_snum(e, rate_key + "_per_level", 0.0, path, data))
	f.unit = str(e.get("unit", ""))
	f.count = int(_num(e, "count", 1.0, path, data))
	f.count_per_level = int(_snum(e, "count_per_level", 0.0, path, data))
	# Negative knockback distance pulls toward the source (pitcher plants).
	f.distance = Fixed.from_float(_snum(e, "distance", 0.0, path, data))
	f.stacks = bool(e.get("stacks", false))
	f.max_stacks = maxi(1, int(_num(e, "max_stacks", 5.0 if f.stacks else 1.0, path, data)))
	f.min_level = maxi(1, int(_num(e, "min_level", 1.0, path, data)))
	f.channel = bool(e.get("channel", false))
	f.below_hp_pct = clampi(int(_num(e, "below_hp_pct", 0.0, path, data)), 0, 100)
	# taunt: seconds the taunter runs faster (at "mul") once the taunt is over.
	f.flee_ticks = _ticks(_num(e, "flee", 0.0, path, data))
	f.splash = Fixed.from_float(_num(e, "splash", 0.0, path, data))
	f.speed = maxi(1, Fixed.speed_per_tick(_num(e, "speed", 9.0, path, data)))
	# attach / plague read their own keys (sim/attach.gd, sim/effects/plague.gd).
	if f.type in ["attach", "plague"]:
		f.params = e
	var duration := _num(e, "duration", default_duration, path, data)
	var duration_step := _snum(e, "duration_per_level", 0.0, path, data)
	if f.type in ["heal", "hot", "heal_zone"]:
		fallback_affects = "ally"
		f.affects = str(e.get("affects", fallback_affects))
	if f.type == "unload":
		f.delay_ticks = _ticks(_num(e, "delay", 0.0, path, data))
	if f.type == "summon" or f.type == "spawn_eggs":
		# For spawners "duration" is the summons' life time; eggs also wait "delay".
		f.life_ticks = _ticks(duration)
		f.delay_ticks = _ticks(_num(e, "delay", 0.0, path, data))
	else:
		f.duration_ticks = _ticks(duration)
		f.duration_per_level_ticks = int(roundf(duration_step * Fixed.TICK_RATE))
	return f


static func _add_hero(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.heroes.has(id) or data.units.has(id):
		data.errors.append("%s: duplicate hero id '%s'" % [path, id])
		return
	var base: Variant = d.get("base_stats", {})
	if not base is Dictionary:
		data.errors.append("%s: base_stats must be an object" % path)
		return
	var b: Dictionary = base
	# The hero's unit side, as if it were a unit file.
	var unit := {"id": id, "name": d.get("name", id), "faction": d.get("faction", ""),
		"description": d.get("description", ""), "tooltip": d.get("tooltip", ""),
		"hp": b.get("hp", 1), "armor": b.get("armor", 0), "speed": b.get("speed", DEFAULT_SPEED),
		"mana": b.get("mana", 0), "mana_regen": b.get("mana_regen", 0.0), "hp_regen": b.get("hp_regen", 0.0),
		"cost": d.get("cost", {}), "build_time": d.get("build_time", DEFAULT_BUILD_TIME),
		"supply": d.get("supply", 1), "radius": d.get("radius", DEFAULT_HERO_RADIUS),
		"tags": [GameData.TAG_HERO, "ground"] + _str_list(d.get("tags", [])), "tier": 3}
	if d.has("circadian"):
		unit["circadian"] = d["circadian"]
	# A flying hero (collision layer "air", e.g. the Hornet Raider) moves as a flyer.
	var coll_v: Variant = d.get("collision", {})
	if coll_v is Dictionary and str((coll_v as Dictionary).get("layer", "ground")) == "air":
		unit["movement"] = "air"
		unit["tags"] = [GameData.TAG_HERO, "air"] + _str_list(d.get("tags", []))
	for k in ["sight", "detection", "attack", "armor_type"]:
		if b.has(k):
			unit[k] = b[k]
	# Heroes are solid like every unit: their collision block (radius, mass)
	# comes from the hero file's top level.
	for k in ["collision", "acceleration", "turn_rate", "flight_height"]:
		if d.has(k):
			unit[k] = d[k]
	_add_unit(unit, id, path, data)
	var h := GameData.HeroDef.new()
	h.id = id
	h.faction = str(d.get("faction", ""))
	h.mercenary = bool(d.get("mercenary", false))
	h.allied = bool(d.get("allied", false))
	var aff: Variant = d.get("affinity", {})
	if aff is Dictionary:
		h.element = str((aff as Dictionary).get("element", ""))
		h.time_affinity = str((aff as Dictionary).get("time", ""))
	h.abilities = _str_list(d.get("abilities", []))
	h.aura = str(d.get("aura", ""))
	h.role = str(d.get("hero_role", ""))
	h.role_text = str(d.get("role_text", ""))
	h.max_level = maxi(1, int(_num(d, "max_level", 10.0, path, data)))
	h.ultimate_level = maxi(1, int(_num(d, "ultimate_level", 6.0, path, data)))
	h.ability_level_step = maxi(1, int(_num(d, "ability_level_step", 2.0, path, data)))
	var per: Variant = d.get("per_level", {})
	if per is Dictionary:
		h.hp_per_level = int(_num(per, "hp", 0.0, path, data))
		h.mana_per_level = int(_num(per, "mana", 0.0, path, data))
		h.dmg_per_level_milli = int(roundf(_num(per, "dmg", 0.0, path, data) * 1000.0))
		h.armor_per_level_milli = int(roundf(_num(per, "armor", 0.0, path, data) * 1000.0))
		h.speed_per_level = Fixed.speed_per_tick(_num(per, "speed", 0.0, path, data))
	var attrs: Variant = d.get("attributes", {})
	if attrs is Dictionary and not (attrs as Dictionary).is_empty():
		h.primary = str(attrs.get("primary", ""))
		if not ATTRIBUTES.has(h.primary):
			data.errors.append("%s: attributes.primary must be str, agi or int" % path)
		for a in ATTRIBUTES:
			var spec: Variant = attrs.get(a, {})
			if not spec is Dictionary:
				data.errors.append("%s: attributes.%s must be an object" % [path, a])
				continue
			h.attr_base_milli[a] = int(roundf(_num(spec, "base", 0.0, path, data) * 1000.0))
			h.attr_per_level_milli[a] = int(roundf(_num(spec, "per_level", 0.0, path, data) * 1000.0))
	var rules: Variant = d.get("attribute_rules", {})
	if rules is Dictionary:
		h.hp_per_str = int(_num(rules, "hp_per_str", 25.0, path, data))
		h.hp_regen_per_str_milli = int(roundf(_num(rules, "hp_regen_per_str", 0.05, path, data) * 1000.0))
		h.armor_per_agi_milli = int(roundf(_num(rules, "armor_per_agi", 0.3, path, data) * 1000.0))
		h.attack_speed_per_agi_milli = int(roundf(_num(rules, "attack_speed_percent_per_agi", 1.0, path, data) * 1000.0))
		h.mana_per_int = int(_num(rules, "mana_per_int", 15.0, path, data))
		h.mana_regen_per_int_milli = int(roundf(_num(rules, "mana_regen_per_int", 0.05, path, data) * 1000.0))
		h.damage_per_primary_milli = int(roundf(_num(rules, "damage_per_primary", 1.0, path, data) * 1000.0))
	if h.role.is_empty():
		h.role = {"str": "fighter", "agi": "assassin", "int": "caster"}.get(h.primary, "fighter")
	var xp: Variant = d.get("xp", {})
	if xp is Dictionary:
		var table: Array[int] = []
		for v: Variant in (xp.get("table", DEFAULT_XP_TABLE) as Array):
			table.append(int(v))
		h.xp_table = table
		h.xp_radius = Fixed.from_float(_num(xp, "radius", DEFAULT_XP_RADIUS, path, data))
		h.xp_unit_base = int(_num(xp, "unit_base", 10.0, path, data))
		h.xp_unit_per_tier = int(_num(xp, "unit_per_tier", 15.0, path, data))
		h.xp_hero_per_level = int(_num(xp, "hero_per_level", 100.0, path, data))
		h.xp_creep_pct = int(_num(xp, "creep_percent", 100.0, path, data))
		h.xp_falloff_pct = int(_num(xp, "level_falloff_percent", 0.0, path, data))
		h.xp_min_pct = mini(100, int(_num(xp, "min_percent", 100.0, path, data)))
	var revive: Variant = d.get("revive", {})
	if revive is Dictionary:
		h.revive_cost_pct = int(_num(revive, "cost_percent", 40.0, path, data))
		h.revive_cost_per_level_pct = int(_num(revive, "cost_per_level_percent", 10.0, path, data))
		h.revive_ticks = _ticks(_num(revive, "time", 20.0, path, data))
		h.revive_per_level_ticks = _ticks(_num(revive, "time_per_level", 5.0, path, data))
	var unit_ids: Array[String] = [id]
	var raw_forms: Variant = d.get("forms", [])
	for f: Variant in (raw_forms if raw_forms is Array else []):
		if not f is Dictionary or not f.has("id") or not f.has("level"):
			data.errors.append("%s: each form needs an id and a level" % path)
			continue
		var fid := str(f["id"])
		if data.units.has(fid) or not _is_valid_id(fid):
			data.errors.append("%s: form id '%s' is invalid or taken" % [path, fid])
			continue
		# A form is the hero's unit with overrides: its own model id, size,
		# speed and (merged) attack, so combat and rendering need no special case.
		var fu: Dictionary = unit.duplicate(true)
		fu["id"] = fid
		fu["name"] = f.get("name", fid)
		fu["radius"] = f.get("radius", unit["radius"])
		if f.has("radius") and unit.get("collision") is Dictionary:
			var coll: Dictionary = (unit["collision"] as Dictionary).duplicate()
			coll["radius"] = f["radius"]
			fu["collision"] = coll
		fu["speed"] = float(unit["speed"]) + float(f.get("speed_bonus", 0.0))
		# Reached by levelling, never bought: no cost keeps forms out of
		# production and balance tooling (revive prices use the base hero).
		fu["cost"] = {}
		# Keep the hero's own extra tags (e.g. diurnal), as its circadian block is kept too;
		# a flying hero's forms fly too.
		fu["tags"] = [GameData.TAG_HERO, unit["tags"][1], GameData.TAG_HERO_FORM] + _str_list(d.get("tags", []))
		if f.get("attack") is Dictionary and unit.get("attack") is Dictionary:
			var atk: Dictionary = (unit["attack"] as Dictionary).duplicate(true)
			atk.merge(f["attack"], true)
			fu["attack"] = atk
		_add_unit(fu, fid, path, data)
		var bonus := {}
		var fattrs: Variant = f.get("attributes", {})
		if fattrs is Dictionary:
			for a in ATTRIBUTES:
				bonus[a] = int(roundf(_num(fattrs, a, 0.0, path, data) * 1000.0))
		h.forms.append({"level": int(f["level"]), "id": fid, "name": str(f.get("name", fid)),
			"attr_bonus_milli": bonus, "abilities": _str_list(f.get("abilities", []))})
		unit_ids.append(fid)
	h.forms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	var raw_unlocks: Variant = d.get("unlocks", [])
	for u: Variant in (raw_unlocks if raw_unlocks is Array else []):
		if not u is Dictionary or not UNLOCK_KINDS.has(str(u.get("kind", ""))):
			data.errors.append("%s: unlocks need a kind (%s)" % [path, ", ".join(UNLOCK_KINDS)])
			continue
		h.unlocks.append({"level": int(_num(u, "level", 1.0, path, data)), "kind": str(u["kind"]),
			"name": str(u.get("name", "")), "description": str(u.get("description", "")),
			"ability": str(u.get("ability", "")), "options": _str_list(u.get("options", [])),
			"radius_bonus": Fixed.from_float(_num(u, "radius_bonus", 0.0, path, data)),
			"percent": int(_num(u, "percent", 0.0, path, data)),
			"radius": Fixed.from_float(_num(u, "radius", 0.0, path, data)),
			"cost_percent": int(_snum(u, "cost_percent", 0.0, path, data)),
			"time_percent": int(_snum(u, "time_percent", 0.0, path, data))})
	h.unlocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	for uid in unit_ids:
		# Bake level 1 attributes into the unit side, so everything reading the
		# UnitDef (panels, balance, the editor) sees the real level 1 hero.
		if not h.primary.is_empty():
			var lv1: Dictionary = h.derived(1)
			var u: GameData.UnitDef = data.units[uid]
			u.hp += lv1["hp"]
			u.mana += lv1["mana"]
			u.armor += lv1["armor"]
			u.attack_damage += lv1["damage"]
		# Forms resolve to the same HeroDef, so hero lookups by type just work.
		data.heroes[uid] = h
