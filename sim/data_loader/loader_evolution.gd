## DataLoader layer 4 (extends loader_buildings.gd): evolution content, the
## synthesised evolution steps and the cross-file checks.
extends "loader_buildings.gd"


static func _add_evolution(category: String, d: Dictionary, id: String, path: String, data: GameData) -> void:
	var table: Dictionary = {"trait": data.traits, "aspect": data.aspects, "combo": data.combos,
		"set_bonus": data.set_bonuses, "super_form": data.super_forms}.get(category, {})
	if category != "element_matrix" and table.has(id):
		data.errors.append("%s: duplicate %s id '%s'" % [path, category, id])
		return
	match category:
		"trait":
			var t := GameData.TraitDef.new()
			t.id = id
			t.name = str(d.get("name", id))
			t.description = str(d.get("description", ""))
			t.icon = str(d.get("icon", ""))
			t.building = str(d.get("building", ""))
			t.max_rank = maxi(1, int(_num(d, "max_rank", 1.0, path, data)))
			t.cost = _cost(d.get("cost", {}), path, data)
			t.ticks = Fixed.seconds_to_ticks(_num(d, "time", 10.0, path, data))
			t.stats = _stats(d.get("stats", {}), path, data)
			t.abilities = _str_list(d.get("abilities", []))
			t.tags = _str_list(d.get("tags", []))
			t.experience = _exp(d.get("experience", null), path, data)
			data.traits[id] = t
		"aspect":
			var a := GameData.AspectDef.new()
			a.id = id
			a.name = str(d.get("name", id))
			a.adjective = str(d.get("adjective", a.name))
			a.description = str(d.get("description", ""))
			a.icon = str(d.get("icon", ""))
			a.color = str(d.get("color", "#ffffff"))
			a.material = str(d.get("material", ""))
			a.vfx = str(d.get("vfx", ""))
			a.buildings = _str_list(d.get("buildings", []))
			a.stats = _stats(d.get("stats", {}), path, data)
			a.abilities = _str_list(d.get("abilities", []))
			a.resist = _int_map(d.get("resist", {}))
			data.aspects[id] = a
		"combo":
			var c := GameData.ComboDef.new()
			c.id = id
			c.name = str(d.get("name", id))
			c.description = str(d.get("description", ""))
			c.icon = str(d.get("icon", ""))
			c.color = str(d.get("color", "#ffffff"))
			c.vfx = str(d.get("vfx", ""))
			c.aspects = _str_list(d.get("aspects", []))
			c.aspects.sort()
			c.stats = _stats(d.get("stats", {}), path, data)
			c.abilities = _str_list(d.get("abilities", []))
			c.takes = _int_map(d.get("takes", {}))
			c.deals = _int_map(d.get("deals", {}))
			data.combos[id] = c
		"set_bonus":
			var sb := GameData.SetBonusDef.new()
			sb.id = id
			sb.name = str(d.get("name", id))
			sb.description = str(d.get("description", ""))
			sb.icon = str(d.get("icon", ""))
			sb.faction = str(d.get("faction", ""))
			sb.species = _str_list(d.get("species", []))
			sb.distinct = int(_num(d, "distinct_buildings", 1.0, path, data))
			sb.form = str(d.get("form", ""))
			sb.stats = _stats(d.get("stats", {}), path, data)
			sb.abilities = _str_list(d.get("abilities", []))
			data.set_bonuses[id] = sb
		"super_form":
			var f := GameData.SuperFormDef.new()
			f.id = id
			f.name = str(d.get("name", id))
			f.description = str(d.get("description", ""))
			f.icon = str(d.get("icon", ""))
			f.faction = str(d.get("faction", ""))
			f.species = _str_list(d.get("species", []))
			f.building = str(d.get("building", ""))
			f.cost = _cost(d.get("cost", {}), path, data)
			f.ticks = Fixed.seconds_to_ticks(_num(d, "time", 30.0, path, data))
			f.cap = maxi(1, int(_num(d, "cap", 1.0, path, data)))
			f.unit = str(d.get("unit", ""))
			f.experience = _exp(d.get("experience", null), path, data)
			var req: Variant = d.get("requires", {})
			if req is Dictionary:
				f.all_buildings = bool(req.get("all_buildings", true))
				f.aspects = _str_list(req.get("aspects", []))
			var variants: Variant = d.get("variants", [])
			if variants is Array:
				for v: Variant in variants:
					if v is Dictionary and v.has("unit"):
						f.variants.append({"unit": str(v["unit"]), "aspect": str(v.get("aspect", "")),
							"last_building": _str_list(v.get("last_building", []))})
			data.super_forms[id] = f
		"element_matrix":
			var deals: Variant = d.get("deals", {})
			if deals is Dictionary:
				for k: Variant in deals:
					data.element_matrix[str(k)] = _int_map(deals[k])
			var hooks: Variant = d.get("hooks", [])
			if hooks is Array:
				for hv: Variant in hooks:
					if not hv is Dictionary:
						continue
					var h := GameData.ElementHookDef.new()
					h.id = str(hv.get("id", ""))
					h.attacker = str(hv.get("attacker", ""))
					h.target = str(hv.get("target", ""))
					h.cleanse = _str_list(hv.get("cleanse", []))
					h.lock = _str_list(hv.get("lock", []))
					h.lock_ticks = Fixed.seconds_to_ticks(_num(hv, "lock_time", 0.0, path, data))
					h.apply_ability = str(hv.get("apply_ability", ""))
					h.vfx = str(hv.get("vfx", ""))
					data.element_hooks.append(h)


## Infusions (one per building with traits) and ascensions (one per super
## form) as MutationDefs in data.evo_steps, so the World runs them like any
## other mutation.
static func _synthesise_steps(data: GameData) -> void:
	var by_building := {}
	var keys := data.traits.keys()
	keys.sort()
	for k: String in keys:
		var t: GameData.TraitDef = data.traits[k]
		if not data.buildings.has(t.building):
			data.errors.append("trait '%s': unknown building '%s'" % [t.id, t.building])
			continue
		if not by_building.has(t.building):
			var m := GameData.MutationDef.new()
			m.id = GameData.INFUSE_PREFIX + t.building
			m.from_unit = GameData.ANY_UNIT
			m.building = t.building
			m.to_unit = ""
			m.kind = GameData.MUTATION_INFUSE
			m.tier = (data.buildings[t.building] as GameData.BuildingDef).tier
			m.keep_hp_pct = true
			by_building[t.building] = m
			data.evo_steps[m.id] = m
		var inf: GameData.MutationDef = by_building[t.building]
		for r: String in t.cost:
			inf.cost[r] = int(inf.cost.get(r, 0)) + t.cost[r]
		inf.ticks = maxi(inf.ticks, t.ticks)
		for ab in t.abilities:
			if not data.abilities.has(ab):
				data.errors.append("trait '%s': unknown ability '%s'" % [t.id, ab])
	for f: GameData.SuperFormDef in data.super_forms.values():
		for u in f.units():
			if not data.units.has(u):
				data.errors.append("super form '%s': unknown unit '%s'" % [f.id, u])
		if not data.buildings.has(f.building):
			data.errors.append("super form '%s': unknown building '%s'" % [f.id, f.building])
			continue
		var m := GameData.MutationDef.new()
		m.id = GameData.ASCEND_PREFIX + f.id
		m.from_unit = GameData.ANY_UNIT
		m.building = f.building
		m.to_unit = f.unit
		m.cost = f.cost
		m.ticks = f.ticks
		m.kind = GameData.MUTATION_ASCEND
		m.super_form = f.id
		m.experience = f.experience
		m.tier = 4
		data.evo_steps[m.id] = m
	for table: Dictionary in [data.aspects, data.combos, data.set_bonuses]:
		for def: Variant in table.values():
			for ab: String in def.abilities:
				if not data.abilities.has(ab):
					data.errors.append("%s: unknown ability '%s'" % [def.id, ab])
	for c: GameData.ComboDef in data.combos.values():
		for a in c.aspects:
			if not data.aspects.has(a):
				data.errors.append("combo '%s': unknown aspect '%s'" % [c.id, a])
	for h in data.element_hooks:
		if not h.apply_ability.is_empty() and not data.abilities.has(h.apply_ability):
			data.errors.append("element hook '%s': unknown ability '%s'" % [h.id, h.apply_ability])


## Cross-file checks, run once everything is loaded.
static func _validate_refs(data: GameData) -> void:
	LootDefs.validate_refs(data)
	for u: GameData.UnitDef in data.units.values():
		for ref: String in [u.pupa_into, u.pupa_cancel_to]:
			if not ref.is_empty() and not data.units.has(ref):
				data.errors.append("unit '%s': metamorphosis names unknown unit '%s'" % [u.id, ref])
	for m: GameData.MutationDef in data.mutations.values():
		# Fusions name their inputs instead of one from_unit.
		if not m.from_unit.is_empty() and not data.units.has(m.from_unit):
			data.errors.append("mutation '%s': unknown from_unit '%s'" % [m.id, m.from_unit])
		for o: Dictionary in m.outputs:
			if not data.units.has(o["unit"]):
				data.errors.append("mutation '%s': unknown output '%s'" % [m.id, o["unit"]])
		if not data.units.has(m.to_unit):
			data.errors.append("mutation '%s': unknown to_unit '%s'" % [m.id, m.to_unit])
		elif m.tier <= 0:
			m.tier = maxi(1, (data.units[m.to_unit] as GameData.UnitDef).tier)
		if not data.buildings.has(m.building):
			data.errors.append("mutation '%s': unknown building '%s'" % [m.id, m.building])
		for t in m.traits:
			if not data.traits.has(t):
				data.errors.append("mutation '%s': unknown trait '%s'" % [m.id, t])
	_synthesise_steps(data)
	for f: GameData.FactionDef in data.factions.values():
		if not f.worker.is_empty() and not data.units.has(f.worker):
			data.errors.append("faction '%s': unknown worker '%s'" % [f.id, f.worker])
		for b in f.start_buildings:
			if not data.buildings.has(b):
				data.errors.append("faction '%s': unknown start building '%s'" % [f.id, b])
		for entry in f.start_units:
			if not data.units.has(entry["id"]):
				data.errors.append("faction '%s': unknown start unit '%s'" % [f.id, entry["id"]])
	for b: GameData.BuildingDef in data.buildings.values():
		if not b.upgrades_to.is_empty():
			var nxt: GameData.BuildingDef = data.buildings.get(b.upgrades_to)
			if nxt == null:
				data.errors.append("building '%s': unknown upgrades_to '%s'" % [b.id, b.upgrades_to])
			elif nxt.half_extents != b.half_extents:
				data.errors.append("building '%s': upgrades_to '%s' needs the same footprint" % [b.id, nxt.id])
			else:
				nxt.upgrades_from = b.id
		if not b.spawner.is_empty() and not data.units.has(b.spawner["unit"]):
			data.errors.append("building '%s': unknown spawner unit '%s'" % [b.id, b.spawner["unit"]])
		for o: Dictionary in b.merc_offers:
			if not data.units.has(o["unit"]):
				data.errors.append("building '%s': unknown mercenary unit '%s'" % [b.id, o["unit"]])
	for u: GameData.UnitDef in data.units.values():
		if not u.death_ability.is_empty() and not data.abilities.has(u.death_ability):
			data.errors.append("unit '%s': unknown death_ability '%s'" % [u.id, u.death_ability])
		for ab in u.abilities:
			if not data.abilities.has(ab):
				data.errors.append("unit '%s': unknown ability '%s'" % [u.id, ab])
		var bz := str(u.zone.get("burn_zone", ""))
		if not bz.is_empty() and not data.burn_zones.has(bz):
			data.errors.append("unit '%s': unknown burn_zone '%s'" % [u.id, bz])
	for h: GameData.HeroDef in data.heroes.values():
		var all := h.abilities.duplicate()
		if not h.aura.is_empty():
			all.append(h.aura)
		for ab in all:
			if not data.abilities.has(ab):
				data.errors.append("hero '%s': unknown ability '%s'" % [h.id, ab])
		for f: Dictionary in h.forms:
			if f["level"] < 2 or f["level"] > h.max_level:
				data.errors.append("hero '%s': form '%s' level must be 2..max_level" % [h.id, f["id"]])
			for ab: String in f["abilities"]:
				if not data.abilities.has(ab):
					data.errors.append("hero '%s': form '%s' unknown ability '%s'" % [h.id, f["id"], ab])
		for u: Dictionary in h.unlocks:
			var refs: Array[String] = []
			refs.assign(u["options"])
			if not str(u["ability"]).is_empty():
				refs.append(u["ability"])
			for ab in refs:
				if not data.abilities.has(ab):
					data.errors.append("hero '%s': unlock at level %d unknown ability '%s'" % [h.id, u["level"], ab])
			if u["kind"] == "choice" and (u["options"] as Array).size() < 2:
				data.errors.append("hero '%s': choice at level %d needs two options" % [h.id, u["level"]])
		if h.xp_table.size() < h.max_level - 1:
			data.errors.append("hero '%s': xp.table needs %d entries (one per level above 1 up to max_level %d)" % [
				h.id, h.max_level - 1, h.max_level])
	for a: GameData.AbilityDef in data.abilities.values():
		for f in a.effects:
			if (f.type == "summon" or f.type == "spawn_eggs") and not data.units.has(f.unit):
				data.errors.append("ability '%s': unknown unit '%s'" % [a.id, f.unit])
