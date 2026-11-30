## DataLoader layer 1 (extends loader_base.gd): units, creeps, attacks,
## circadian blocks and the damage table.
extends "loader_base.gd"


static func _add_unit(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.units.has(id):
		data.errors.append("%s: duplicate unit id '%s'" % [path, id])
		return
	var u := GameData.UnitDef.new()
	u.id = id
	u.name = str(d.get("name", id))
	u.description = str(d.get("description", ""))
	u.tooltip = str(d.get("tooltip", ""))
	u.faction = str(d.get("faction", ""))
	u.hp = _req_positive_int(d, "hp", path, data)
	u.armor = int(_num(d, "armor", 0.0, path, data))
	u.supply = int(_num(d, "supply", 1.0, path, data))
	u.acquire_range = Fixed.from_float(_num(d, "sight", DEFAULT_SIGHT, path, data))
	u.detection = Fixed.from_float(_num(d, "detection", 0.0, path, data))
	u.armor_type = _enum(d, "armor_type", "medium", GameData.ARMOR_TYPES, path, data)
	var attack: Variant = d.get("attack")
	if attack is Dictionary:
		_load_attack(u, attack, path, data)
	var movement := str(d.get("movement", "ground"))
	if movement != "ground" and movement != "air":
		data.errors.append("%s: movement must be 'ground' or 'air'" % path)
	u.air = movement == "air"
	if u.air:
		u.flight_height = Fixed.from_float(_num(d, "flight_height", DEFAULT_FLIGHT_HEIGHT, path, data))
	elif d.has("flight_height"):
		# Hover: a low flyer that stays on the ground layer (ground melee
		# reaches it, it walks around walls); the height is for the client.
		u.flight_height = Fixed.from_float(_num(d, "flight_height", 0.0, path, data))
	if u.air and CollisionDef.blocks_pathing(d, false):
		data.errors.append("%s: flying units cannot block pathing" % path)
	if not u.air and u.attack_damage > 0 and not u.is_ranged() and u.attack_targets.has("air"):
		data.errors.append("%s: a ground melee attack cannot hit air (set can_target_air false)" % path)
	u.speed = Fixed.speed_per_tick(_num(d, "speed", DEFAULT_SPEED, path, data))
	u.acceleration = Fixed.accel_per_tick(_num(d, "acceleration", DEFAULT_ACCELERATION, path, data))
	u.turn_rate = Fixed.turn_rate_per_tick(_num(d, "turn_rate", DEFAULT_TURN_RATE, path, data))
	u.follow_match_speed = bool(d.get("follow_match_speed", false))
	u.radius = Fixed.from_float(CollisionDef.unit_radius(d))
	u.mass = maxi(1, roundi(CollisionDef.unit_mass(d) * 100.0))
	u.layer = CollisionDef.LAYERS[CollisionDef.unit_layer(d)]
	if (u.layer == CollisionDef.LAYER_AIR) != u.air:
		data.errors.append("%s: collision.layer does not match movement" % path)
	u.can_be_pushed = CollisionDef.can_be_pushed(d)
	u.blocks_pathing = CollisionDef.blocks_pathing(d, false)
	u.tags = _str_list(d.get("tags", []))
	_load_circadian(u, d.get("circadian"), path, data)
	if d.has("sleeps_at"):
		u.sleeps_at = _enum(d, "sleeps_at", "", ["day", "night"], path, data)
	u.cost = _cost(d.get("cost", {}), path, data)
	u.build_ticks = Fixed.seconds_to_ticks(_num(d, "build_time", DEFAULT_BUILD_TIME, path, data))
	var gather: Variant = d.get("gather")
	if gather is Dictionary:
		u.gather_amount = int(_num(gather, "amount", DEFAULT_GATHER_AMOUNT, path, data))
		u.gather_ticks = Fixed.seconds_to_ticks(_num(gather, "time", DEFAULT_GATHER_TIME, path, data))
		u.gather_resources = _str_list(gather.get("resources", []))
	elif u.has_tag(GameData.TAG_WORKER):
		u.gather_amount = DEFAULT_GATHER_AMOUNT
		u.gather_ticks = Fixed.seconds_to_ticks(DEFAULT_GATHER_TIME)
	u.tier = int(_num(d, "tier", 1.0, path, data))
	u.level = maxi(1, int(_num(d, "level", float(u.tier), path, data)))
	u.mana = int(_num(d, "mana", 0.0, path, data))
	u.mana_regen_milli = _per_tick_milli(_num(d, "mana_regen", 0.0, path, data))
	u.hp_regen_milli = _per_tick_milli(_num(d, "hp_regen", 0.0, path, data))
	u.abilities = _str_list(d.get("abilities", []))
	u.xp_bounty = int(_num(d, "xp", -1.0, path, data)) if d.has("xp") else -1
	u.encircle_resist = clampi(int(_num(d, "encircle_resist", -1.0, path, data)), -1, 100) if d.has("encircle_resist") else -1
	u.taunt_resist = clampi(int(_num(d, "taunt_resist", -1.0, path, data)), -1, 100) if d.has("taunt_resist") else -1
	u.energy = bool(d.get("energy", false))
	u.worker_flees = bool(d.get("worker_flees", false))
	u.combat_class = str(d.get("combat_class", ""))
	u.zone = (d.get("zone", {}) as Dictionary).duplicate(true) if d.get("zone") is Dictionary else {}
	u.ignites = bool(d.get("ignites", false))
	var meta: Variant = d.get("metamorphosis")
	if meta is Dictionary:
		u.pupa_into = str(meta.get("into", ""))
		u.pupa_ticks = maxi(1, Fixed.seconds_to_ticks(_num(meta, "time", 20.0, path, data)))
		u.pupa_cancel_to = str(meta.get("cancel_to", ""))
	_load_creep(u, d, path, data)
	data.units[id] = u


## Neutral creep extras: bounty, threat class, death ability, life
## (docs/NEUTRALS.md). Loot comes from sim/loot.gd tables; sleeps_at above.
static func _load_creep(u: GameData.UnitDef, d: Dictionary, path: String, data: GameData) -> void:
	var creep: Variant = d.get("creep")
	if not creep is Dictionary:
		return
	u.creep_size = str(creep.get("size", ""))
	u.death_ability = str(creep.get("death_ability", ""))
	u.threat_class = str(creep.get("threat_class", ""))
	u.boss = bool(creep.get("boss", false))
	var life := _num(creep, "life", 0.0, path, data)
	u.creep_life_ticks = Fixed.seconds_to_ticks(life) if life > 0.0 else 0
	u.creep_bounty = _cost(creep.get("bounty", {}), path, data)


static func _load_attack(u: GameData.UnitDef, attack: Dictionary, path: String, data: GameData) -> void:
	u.attack_damage = int(roundf(_num(attack, "dmg", 0.0, path, data)))
	var range_f := _num(attack, "range", 0.0, path, data)
	u.attack_range = Fixed.from_float(range_f)
	u.attack_min_range = Fixed.from_float(_num(attack, "min_range", 0.0, path, data))
	u.attack_cooldown_ticks = Fixed.seconds_to_ticks(_num(attack, "cooldown", 1.0, path, data))
	var windup := _num(attack, "windup", 0.0, path, data)
	# Clamped so a strike always lands before the next attack may start.
	u.attack_windup_ticks = mini(Fixed.seconds_to_ticks(windup), u.attack_cooldown_ticks) if windup > 0.0 else 0
	var default_kind := "ranged" if range_f > LEGACY_MELEE_MAX_RANGE else "melee"
	var kind := _enum(attack, "kind", default_kind, ["melee", "ranged"], path, data)
	u.attack_kind = GameData.ATTACK_RANGED if kind == "ranged" else GameData.ATTACK_MELEE
	if u.is_ranged():
		u.projectile_speed = maxi(1, Fixed.speed_per_tick(_num(attack, "projectile_speed", DEFAULT_PROJECTILE_SPEED, path, data)))
		u.projectile_homing = bool(attack.get("homing", true))
		u.trajectory = "homing" if u.projectile_homing else "direct"
		if attack.has("trajectory"):
			u.trajectory = _enum(attack, "trajectory", u.trajectory, ["homing", "direct", "ballistic"], path, data)
			u.projectile_homing = u.trajectory == "homing"
		if u.trajectory == "ballistic":
			u.arc_height = Fixed.from_float(_num(attack, "arc_height", DEFAULT_ARC_HEIGHT, path, data))
	u.splash_radius = Fixed.from_float(_num(attack, "splash_radius", 0.0, path, data))
	u.splash_edge_pct = clampi(int(_num(attack, "splash_falloff", 100.0, path, data)), 0, 100)
	u.damage_type = _enum(attack, "damage_type", "pierce" if u.is_ranged() else "bite", GameData.DAMAGE_TYPES, path, data)
	var bonus: Variant = attack.get("bonus_vs", {})
	if bonus is Dictionary:
		for tag: Variant in bonus:
			u.bonus_vs[str(tag)] = int(_num(bonus, tag, 100.0, path, data))
	# can_target_* win over the deprecated "targets" list.
	if attack.has("targets"):
		u.attack_targets = _str_list(attack["targets"])
	if attack.has("can_target_ground") or attack.has("can_target_air"):
		u.attack_targets = []
		if bool(attack.get("can_target_ground", true)):
			u.attack_targets.append("ground")
		if bool(attack.get("can_target_air", false)):
			u.attack_targets.append("air")


## circadian {day: {damage_pct, armor_pct, speed_pct, regen_pct, vision}, night: {...}}
## -> UnitDef.circadian {phase: {damage, armor, speed, regen}} + vision_day/night.
static func _load_circadian(u: GameData.UnitDef, block: Variant, path: String, data: GameData) -> void:
	if not block is Dictionary:
		return
	for phase: String in ["day", "night"]:
		var p: Variant = (block as Dictionary).get(phase, {})
		if not p is Dictionary:
			continue
		var mods := {}
		for stat: String in ["damage", "armor", "speed", "regen"]:
			var key := stat + "_pct"
			if (p as Dictionary).has(key):
				var v: Variant = p[key]
				if not (v is int or v is float) or absf(float(v)) > 100.0:
					data.errors.append("%s: circadian.%s.%s must be a percent" % [path, phase, key])
					continue
				mods[stat] = int(v)
		u.circadian[phase] = mods
		if (p as Dictionary).has("vision"):
			var vis := Fixed.from_float(_num(p, "vision", 0.0, path, data))
			if phase == "day":
				u.vision_day = vis
			else:
				u.vision_night = vis


static func _add_damage_table(d: Dictionary, path: String, data: GameData) -> void:
	if not data.damage_table.is_empty():
		data.errors.append("%s: only one damage table is allowed" % path)
		return
	var rows: Variant = d.get("multipliers", {})
	if not rows is Dictionary:
		data.errors.append("%s: multipliers must be an object" % path)
		return
	for dt: Variant in rows:
		var row: Variant = rows[dt]
		if not GameData.DAMAGE_TYPES.has(str(dt)) or not row is Dictionary:
			data.errors.append("%s: bad damage type row '%s'" % [path, dt])
			continue
		var out := {}
		for at: Variant in row:
			if not GameData.ARMOR_TYPES.has(str(at)):
				data.errors.append("%s: unknown armor type '%s'" % [path, at])
				continue
			out[str(at)] = int(_num(row, at, 100.0, path, data))
		data.damage_table[str(dt)] = out
