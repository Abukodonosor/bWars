## Mode start content: what a player gets on top of (or instead of) the
## faction start block: a starting hero at the mode's start level, a fixed
## army and a budget army. Called by MapSetup for each start location, after
## the start block, so ids stay deterministic (start by player, then this).
##
## Pure helpers (army_price, draft_army, hero_for) are static so the start
## screen and tests can use them without a World.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")

## How far in front of the start location the army forms up (world units).
const ARMY_ROW := 7.0
const ARMY_SPACING := 1.4
const ARMY_COLUMNS := 8


## Spawns the mode's hero and armies for `player` around `origin` (world
## units), facing `toward` (unit vector). Returns spawned entity ids.
static func spawn_extras(world, player: int, faction_id: String, species_id: String, origin: Vector2,
		toward: Vector2, errors: Array[String]) -> Array[int]:
	var rules = world.rules
	var ids: Array[int] = []
	var side := Vector2(-toward.y, toward.x)
	if rules.start_with_hero:
		var hero := hero_for(world.data, faction_id)
		if hero.is_empty():
			errors.append("start %d: faction '%s' has no hero" % [player, faction_id])
		else:
			var h = world.spawn_unit(hero, player, _fp(origin + toward * (ARMY_ROW - 2.0)))
			ids.append(h.id)
			grant_level(world, h, rules.hero_start_level)
	var army: Array[Dictionary] = []
	for entry in rules.army_units:
		if world.data.units.has(entry["id"]):
			army.append(entry)
		else:
			errors.append("start %d: unknown army unit '%s'" % [player, entry["id"]])
	if rules.army_budget > 0:
		army.append_array(draft_army(world.data, faction_id, species_id, rules.army_budget))
	var n := 0
	for entry in army:
		n += int(entry["count"])
	var i := 0
	for entry in army:
		for k in int(entry["count"]):
			var col := i % ARMY_COLUMNS - (mini(n, ARMY_COLUMNS) - 1) / 2.0
			var row := i / ARMY_COLUMNS
			var p := origin + toward * (ARMY_ROW + row * ARMY_SPACING) + side * col * ARMY_SPACING
			var e = world.spawn_unit(entry["id"], player, world.free_spot_for(entry["id"], _fp(p)))
			ids.append(e.id)
			i += 1
	return ids


## Levels a fresh hero up to `level` (capped by the rules' max level).
static func grant_level(world, hero, level: int) -> void:
	var r = world.heroes.record_of(hero)
	if r == null or level <= 1:
		return
	var h: GameData.HeroDef = world.heroes.def_of(r)
	world.heroes.add_xp(hero, h.xp_for_level(level) - r.xp)


## The faction's hero: lowest id among heroes of that faction ("" if none).
static func hero_for(data: GameData, faction_id: String) -> String:
	var ids := data.heroes.keys()
	ids.sort()
	for id: String in ids:
		if (data.heroes[id] as GameData.HeroDef).faction == faction_id:
			return id
	return ""


## Budget price of a unit: its own cost plus the cheapest way to make it
## (mutation cost + the source unit's price), food and minerals added up.
static func army_price(data: GameData, unit_id: String, _seen: Dictionary = {}) -> int:
	var ud: GameData.UnitDef = data.units.get(unit_id)
	if ud == null:
		return 0
	var own := _sum(ud.cost)
	if _seen.has(unit_id):
		return own
	_seen[unit_id] = true
	var best := -1
	var mids := data.mutations.keys()
	mids.sort()
	for mid: String in mids:
		var m: GameData.MutationDef = data.mutations[mid]
		if m.to_unit == unit_id and m.from_unit != unit_id:
			var p := _sum(m.cost) + army_price(data, m.from_unit, _seen)
			if best < 0 or p < best:
				best = p
	_seen.erase(unit_id)
	return own + maxi(best, 0)


## Fighters a budget army may hold: units of the faction that do not gather,
## are not heroes and cost something, minus other species' exclusives.
static func army_pool(data: GameData, faction_id: String, species_id: String = "") -> Array[String]:
	var out: Array[String] = []
	var ids := data.units.keys()
	ids.sort()
	for id: String in ids:
		var ud: GameData.UnitDef = data.units[id]
		if ud.faction != faction_id or ud.gather_amount > 0 or ud.has_tag(GameData.TAG_HERO) \
				or ud.has_tag(GameData.TAG_HERO_FORM) or data.heroes.has(id):
			continue
		if data.species_only.has(id) and not (data.species_only[id] as Array).has(species_id):
			continue
		if data.species_removed.has(id) and (data.species_removed[id] as Array).has(species_id):
			continue
		if army_price(data, id) > 0:
			out.append(id)
	return out


## Spends `budget` on a mixed army, deterministically: round-robin over the
## pool from the cheapest unit, adding one of each that still fits, until
## nothing fits. Returns [{id, count}] in pool order.
static func draft_army(data: GameData, faction_id: String, species_id: String, budget: int) -> Array[Dictionary]:
	var pool := army_pool(data, faction_id, species_id)
	var prices := {}
	for id in pool:
		prices[id] = army_price(data, id)
	pool.sort_custom(func(a: String, b: String) -> bool:
		return prices[a] < prices[b] or (prices[a] == prices[b] and a < b))
	var counts := {}
	var left := budget
	var bought := true
	while bought:
		bought = false
		for id in pool:
			if prices[id] <= left:
				left -= prices[id]
				counts[id] = int(counts.get(id, 0)) + 1
				bought = true
	var out: Array[Dictionary] = []
	for id in pool:
		if counts.has(id):
			out.append({"id": id, "count": counts[id]})
	return out


## Fighters the waves send when the mode lists none: the opponent faction's
## army pool, cheapest first.
static func wave_units(data: GameData, faction_id: String, species_id: String = "") -> Array[String]:
	var pool := army_pool(data, faction_id, species_id)
	var prices := {}
	for id in pool:
		prices[id] = army_price(data, id)
	pool.sort_custom(func(a: String, b: String) -> bool:
		return prices[a] < prices[b] or (prices[a] == prices[b] and a < b))
	return pool


static func _sum(cost: Dictionary) -> int:
	var t := 0
	for k: String in cost:
		t += int(cost[k])
	return t


static func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))
