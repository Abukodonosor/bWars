## Data side of the roster battles (roster_battle.gd extends this): the shipped
## data with species overrides, unit costs, species clones and equal-cost army
## specs. Split from roster_battle.gd to keep each file under the line limit.
extends RefCounted

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Balance = preload("res://sim/balance.gd")


static var _cache: Dictionary = {}


## The shipped data, optionally with a species overlay's unit overrides
## applied (the sim loads overlays only as add/remove lists for now).
static func data_for(species: String = "") -> GameData:
	if _cache.has(species):
		return _cache[species]
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	assert(data.is_valid(), "data invalid: %s" % [data.errors])
	if not species.is_empty():
		var root := DataLoader.default_data_dir()
		var sp: Dictionary = _read(root.path_join("factions/species/%s.json" % species))
		var units: Dictionary = sp.get("override", {}).get("units", {})
		for id: String in units:
			var path := _unit_path(root, data.units[id].faction, id)
			var merged := _merge(_read(path), units[id])
			data.units.erase(id)
			DataLoader._add_unit(merged, id, path, data)
	_cache[species] = data
	return data


static func _unit_path(root: String, faction: String, id: String) -> String:
	return root.path_join("units/%s/%s.json" % [faction, id])


static func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func _merge(base: Dictionary, patch: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k: String in patch:
		if out.get(k) is Dictionary and patch[k] is Dictionary:
			out[k] = _merge(out[k], patch[k])
		else:
			out[k] = patch[k]
	return out


## Species clone id -> base id (clones carry a species' overrides so two
## species can fight in one world; see species_matchup_data).
static var _alias: Dictionary = {}


static func cost(data: GameData, id: String) -> int:
	return maxi(1, Balance.cost_sum(Balance.total_cost(data, _alias.get(id, id))))


## Data where each listed species' overridden units also exist as clones
## "<species>__<unit>", so Red and Yellow armies can meet in one world.
static func species_matchup_data(species_ids: Array) -> GameData:
	var key := "matchup:" + ",".join(species_ids)
	if _cache.has(key):
		return _cache[key]
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var root := DataLoader.default_data_dir()
	for sp_id: String in species_ids:
		var sp: Dictionary = _read(root.path_join("factions/species/%s.json" % sp_id))
		var units: Dictionary = sp.get("override", {}).get("units", {})
		for id: String in units:
			var path := _unit_path(root, data.units[id].faction, id)
			var clone := species_id(sp_id, id)
			var merged := _merge(_read(path), units[id])
			merged["id"] = clone
			DataLoader._add_unit(merged, clone, path, data)
			_alias[clone] = id
	_cache[key] = data
	return data


## The unit id a species fields in a species_matchup_data world.
static func species_id(species: String, id: String) -> String:
	return "%s__%s" % [species, id]


## A mix with each unit replaced by its species clone where one exists.
static func species_mix(data: GameData, species: String, mix: Array) -> Array:
	var out := []
	for m in mix:
		var clone := species_id(species, m[0])
		out.append([clone if data.units.has(clone) else m[0], m[1]])
	return out


## How many of `id` `budget` buys: rounded, at least one.
static func count_for(data: GameData, id: String, budget: int) -> int:
	return maxi(1, roundi(float(budget) / cost(data, id)))


## An army spec: Array of [unit id, count]. `mix` is [[id, budget share 0..1], ...].
## Every listed unit gets at least one; the rest of the budget goes, one unit
## at a time, to the unit furthest below its share, while it fits (both
## armies of a battle then cost the same within one cheap unit).
static func army(data: GameData, mix: Array, budget: int) -> Array:
	var counts := []
	var spent := 0
	for m in mix:
		var n := maxi(1, int(budget * float(m[1])) / cost(data, m[0]))
		counts.append(n)
		spent += n * cost(data, m[0])
	while true:
		var pick := -1
		var gap := 0.0
		for i in mix.size():
			var c := cost(data, mix[i][0])
			var deficit: float = budget * float(mix[i][1]) - counts[i] * c
			# A unit may overshoot the budget by at most half its cost.
			if spent + c - budget > c / 2:
				continue
			if pick < 0 or deficit > gap:
				pick = i
				gap = deficit
		if pick < 0 or gap <= 0.0:
			break
		counts[pick] += 1
		spent += cost(data, mix[pick][0])
	var out := []
	for i in mix.size():
		out.append([mix[i][0], counts[i]])
	return out


static func army_cost(data: GameData, spec: Array) -> int:
	var c := 0
	for s in spec:
		c += cost(data, s[0]) * s[1]
	return c
