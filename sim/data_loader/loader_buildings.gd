## DataLoader layer 3 (extends loader_abilities.gd): buildings, mutations
## and factions.
extends "loader_abilities.gd"


static func _add_building(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.buildings.has(id):
		data.errors.append("%s: duplicate building id '%s'" % [path, id])
		return
	var b := GameData.BuildingDef.new()
	b.id = id
	b.name = str(d.get("name", id))
	b.description = str(d.get("description", ""))
	b.tooltip = str(d.get("tooltip", ""))
	b.faction = str(d.get("faction", ""))
	b.hp = _req_positive_int(d, "hp", path, data)
	b.armor = int(_num(d, "armor", 0.0, path, data))
	b.supply = int(_num(d, "supply", 0.0, path, data))
	b.tier = int(_num(d, "tier", 1.0, path, data))
	b.cost = _cost(d.get("cost", {}), path, data)
	var build: Variant = d.get("build")
	if build is Dictionary:
		b.build_ticks = Fixed.seconds_to_ticks(_num(build, "time", DEFAULT_BUILD_TIME, path, data))
		b.workers_required = clampi(int(_num(build, "workers_required", 1.0, path, data)), 1, MAX_BUILD_WORKERS)
		b.workers_max = clampi(int(_num(build, "workers_max", b.workers_required, path, data)), b.workers_required, MAX_BUILD_WORKERS)
		b.build_speedup = int(_num(build, "speedup", 0.0, path, data))
		b.cancel_refund = mini(100, int(_num(build, "cancel_refund", 75.0, path, data)))
	elif d.has("build_time"):
		b.build_ticks = Fixed.seconds_to_ticks(_num(d, "build_time", 0.0, path, data))
	b.requires = _str_list(d.get("requires", []))
	b.mutation_slots = maxi(0, int(_num(d, "mutation_slots", 0.0, path, data)))
	b.produces = _str_list(d.get("produces", []))
	b.income = _cost(d.get("income", {}), path, data)
	var tunnel: Variant = d.get("tunnel")
	if tunnel is Dictionary:
		b.tunnel_travel_ticks = Fixed.seconds_to_ticks(_num(tunnel, "travel_time", 2.0, path, data))
		b.tunnel_capacity = int(_num(tunnel, "capacity", 0.0, path, data))
	var place: Variant = d.get("placement")
	if place is Dictionary:
		b.place_near = _str_list(place.get("near", []))
		b.place_gap = Fixed.from_float(_num(place, "radius", 0.0, path, data))
		b.place_dig = bool(place.get("dig", false))
	b.upgrades_to = str(d.get("upgrades_to", ""))
	b.base_tier = int(_num(d, "base_tier", 0.0, path, data))
	b.requires_base_tier = maxi(1, int(_num(d, "requires_base_tier", 1.0, path, data)))
	var tavern: Variant = d.get("tavern")
	if tavern is Dictionary:
		b.tavern_radius = Fixed.from_float(_num(tavern, "hire_radius", 8.0, path, data))
		b.tavern_hires = maxi(1, int(_num(tavern, "hires_per_player", 1.0, path, data)))
	var fp := CollisionDef.footprint(d)
	b.half_extents = Vector2i(fp.x * Fixed.SCALE / 2, fp.y * Fixed.SCALE / 2)
	b.radius = maxi(b.half_extents.x, b.half_extents.y)
	b.blocks_pathing = CollisionDef.blocks_pathing(d, true)
	b.tags = _str_list(d.get("tags", []))
	b.armor_type = _enum(d, "armor_type", "structure", GameData.ARMOR_TYPES, path, data)
	b.role = _enum(d, "role", "", GameData.BUILDING_ROLES, path, data)
	b.is_main_base = bool(d.get("is_main_base", false))
	b.purpose = str(d.get("purpose", ""))
	b.slot = str(d.get("slot", ""))
	b.slot_hint = str(d.get("slot_hint", ""))
	b.cancel_rules = d.get("cancel_rules", {}) if d.get("cancel_rules") is Dictionary else {}
	# Main buildings (role "base": hive, nest) see farther.
	var default_sight := DEFAULT_BUILDING_SIGHT
	if b.role == "base":
		default_sight = DEFAULT_MAIN_SIGHT
	b.sight = Fixed.from_float(_num(d, "sight", default_sight, path, data))
	b.detection = Fixed.from_float(_num(d, "detection", 0.0, path, data))
	var attack: Variant = d.get("attack")
	if attack is Dictionary:
		var wpn := GameData.UnitDef.new()
		wpn.id = id
		wpn.name = b.name
		wpn.faction = b.faction
		wpn.hp = b.hp
		wpn.armor_type = b.armor_type
		wpn.tags = b.tags
		_load_attack(wpn, attack, path, data)
		# A tower notices exactly what it can shoot (edge to edge).
		wpn.acquire_range = wpn.attack_range + b.radius
		b.weapon = wpn
	var dest: Variant = d.get("destructible")
	if dest is Dictionary:
		b.destructible = true
		var respawn := _num(dest, "respawn", 0.0, path, data)
		b.dest_respawn_ticks = Fixed.seconds_to_ticks(respawn) if respawn > 0.0 else 0
		b.dest_xp = int(_num(dest, "xp", 0.0, path, data))
		b.dest_bounty = _cost(dest.get("bounty", {}), path, data)
		b.dest_loot = str(dest.get("loot", ""))
		var sp: Variant = dest.get("spawner")
		if sp is Dictionary:
			b.spawner = {"unit": str(sp.get("unit", "")), "count": maxi(1, int(_num(sp, "count", 1.0, path, data))),
				"interval_ticks": Fixed.seconds_to_ticks(_num(sp, "interval", 20.0, path, data)),
				"max_alive": maxi(1, int(_num(sp, "max_alive", 1.0, path, data)))}
	var merc: Variant = d.get("mercenary")
	if merc is Dictionary:
		b.merc_radius = Fixed.from_float(_num(merc, "hire_radius", 8.0, path, data))
		var offers: Variant = merc.get("offers", [])
		if offers is Array:
			for o: Variant in offers:
				if not o is Dictionary or not o.has("unit"):
					data.errors.append("%s: mercenary offers need a unit" % path)
					continue
				b.merc_offers.append({"unit": str(o["unit"]), "cost": _cost(o.get("cost", {}), path, data),
					"stock": maxi(1, int(_num(o, "stock", 1.0, path, data))),
					"restock_ticks": Fixed.seconds_to_ticks(_num(o, "restock", 60.0, path, data))})
	data.buildings[id] = b


static func _add_mutation(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.mutations.has(id):
		data.errors.append("%s: duplicate mutation id '%s'" % [path, id])
		return
	var m := GameData.MutationDef.new()
	m.id = id
	m.from_unit = str(d.get("from_unit", ""))
	m.building = str(d.get("building", ""))
	m.to_unit = str(d.get("to_unit", ""))
	m.description = str(d.get("description", ""))
	m.cost = _cost(d.get("cost", {}), path, data)
	if not d.has("time"):
		data.errors.append("%s: mutation '%s' needs 'time' (seconds)" % [path, id])
	m.ticks = Fixed.seconds_to_ticks(_num(d, "time", 1.0, path, data))
	m.tier = int(_num(d, "tier", 0.0, path, data))
	m.requires = _str_list(d.get("requires", []))
	m.requires_research = _str_list(d.get("requires_research", []))
	m.requires_base_tier = maxi(1, int(_num(d, "requires_base_tier", 1.0, path, data)))
	m.requires_hero_level = int(_num(d, "requires_hero_level", 0.0, path, data))
	m.time_of_day = str(d.get("time_of_day", ""))
	if not m.time_of_day in ["", "day", "night"]:
		data.errors.append("%s: time_of_day must be day or night" % path)
	m.keep_hp_pct = bool(d.get("keep_hp_pct", true))
	m.traits = _str_list(d.get("traits", []))
	m.experience = _exp(d.get("experience", null), path, data)
	m.consume_pct = clampi(int(_num(d, "consume_pct", 100.0, path, data)), 0, 100)
	m.rank = int(_num(d, "rank", 0.0, path, data))
	_inputs_outputs(m, d, path, data)
	data.mutations[id] = m


## inputs/outputs (fusion buildings); defaults: one from_unit in, one to_unit out.
static func _inputs_outputs(m: GameData.MutationDef, d: Dictionary, path: String, data: GameData) -> void:
	for v: Variant in (d.get("inputs", []) as Array):
		if v is Dictionary and v.has("match"):
			m.inputs.append({"match": str(v["match"]), "count": maxi(1, int(v.get("count", 1)))})
	for v: Variant in (d.get("outputs", []) as Array):
		if v is Dictionary and v.has("unit"):
			m.outputs.append({"unit": str(v["unit"]), "count": maxi(1, int(v.get("count", 1)))})
	if m.inputs.is_empty() and not m.from_unit.is_empty():
		m.inputs.append({"match": m.from_unit, "count": 1})
	if m.outputs.is_empty() and not m.to_unit.is_empty():
		m.outputs.append({"unit": m.to_unit, "count": 1})
	if m.to_unit.is_empty() and not m.outputs.is_empty():
		m.to_unit = m.outputs[0]["unit"]
	if m.input_count() < 1 or m.input_count() > 3:
		data.errors.append("%s: a mutation takes 1 to 3 units in all" % path)
	m.combine = _enum(d, "combine", "warrior", ["warrior", "max", "sum"], path, data)
	m.input_timeout = Fixed.seconds_to_ticks(_num(d, "input_timeout", 0.0, path, data))


static func _add_faction(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.factions.has(id):
		data.errors.append("%s: duplicate faction id '%s'" % [path, id])
		return
	var f := GameData.FactionDef.new()
	f.id = id
	f.name = str(d.get("name", id))
	f.worker = str(d.get("worker", ""))
	f.max_heroes = int(_num(d, "max_heroes", 1.0, path, data))
	f.cancel_rules = d.get("cancel_rules", {}) if d.get("cancel_rules") is Dictionary else {}
	var tiers: Variant = d.get("hero_tiers")
	if tiers is Array:
		f.hero_tiers.clear()
		for t: Variant in tiers:
			f.hero_tiers.append(int(t))
	var start: Variant = d.get("start", {})
	if start is Dictionary:
		f.start_resources = _cost(start.get("resources", {}), path, data)
		f.start_buildings = _str_list(start.get("buildings", []))
		var units: Variant = start.get("units", [])
		if units is Array:
			for entry: Variant in units:
				if entry is Dictionary and entry.has("id"):
					f.start_units.append({"id": str(entry["id"]), "count": maxi(0, int(entry.get("count", 1)))})
				else:
					data.errors.append("%s: start.units entries need an id" % path)
	data.factions[id] = f
