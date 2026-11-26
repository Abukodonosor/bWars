## Deterministic army battles for the roster tests and the balance matrix:
## equal-cost armies on open ground, a simple scripted AI that uses every
## ability, species overrides, and the day/night clock frozen by day or night.
extends RefCounted

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Balance = preload("res://sim/balance.gd")

## Battle line distance between the two armies' centres.
const GAP := 14.0
## How often the scripted AI looks for casts and idle units.
const AI_EVERY := 5

enum Formation { LINE, CLUMP, SPREAD }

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


## Fights two armies to the end (or `max_ticks`). Result: {"winner": 0|1|-1,
## "value": [cost-weighted HP fraction left per side], "ticks", "hash", "world"}.
## A timeout goes to the side with more value left (draw within 5%).
## `opts` per side: {"kite": true} (ranged units step back from melee that
## gets close), {"focus": unit id} (everyone attacks that enemy type first).
static func fight(data: GameData, a: Array, b: Array, formation_a := Formation.LINE,
		formation_b := Formation.LINE, time_of_day := "", max_ticks := 1600, seed_value := 7,
		opts := [{}, {}]) -> Dictionary:
	var w := World.new(data, seed_value, 2)
	w.configure_day_night(Balance.frozen_clock(data, time_of_day))
	spawn_army(w, 0, a, formation_a)
	spawn_army(w, 1, b, formation_b)
	return run(w, max_ticks, opts)


static func spawn_army(w: World, side: int, spec: Array, formation: int, x0 := -1.0) -> Array[int]:
	var ids: Array[int] = []
	var x := (0.0 if side == 0 else GAP) if x0 < 0.0 else x0
	var back := -1.0 if side == 0 else 1.0
	var k := 0
	var total := 0
	for s in spec:
		total += s[1]
	# Ranged and support units stand one row behind the melee.
	var ordered := spec.duplicate()
	ordered.sort_custom(func(p, q): return _row(w.data, p[0]) < _row(w.data, q[0]))
	var fighters: Array[int] = []
	for s in ordered:
		for i in s[1]:
			var pos := _slot(formation, k, total, _row(w.data, s[0]))
			var e := w.spawn_unit(s[0], side, Vector2i(Fixed.from_float(x + back * pos.x), Fixed.from_float(pos.y)))
			ids.append(e.id)
			if (w.data.units[s[0]] as GameData.UnitDef).attack_damage > 0:
				fighters.append(e.id)
			k += 1
	# Unarmed units (healers) follow the army instead (script_ai).
	w.issue(Command.attack_move(0, side, fighters, Vector2i(Fixed.from_float(GAP - x), 0)))
	return ids


static func _row(data: GameData, id: String) -> int:
	var u: GameData.UnitDef = data.units[id]
	if u.has_tag("siege"):
		return 2
	if u.attack_damage <= 0 or u.is_ranged() or u.has_tag("support"):
		return 1
	return 0


static func _slot(formation: int, k: int, n: int, row: int) -> Vector2:
	match formation:
		Formation.CLUMP:
			# Packed tight: 0.9 apart in a square block.
			var side := maxi(1, ceili(sqrt(float(n))))
			return Vector2(float(k / side) * 0.9 + row * 0.9, (float(k % side) - side / 2.0) * 0.9)
		Formation.SPREAD:
			# Wide: 3.2 apart in two loose rows.
			return Vector2(float(k % 2) * 3.0 + row * 1.5, (float(k / 2) - n / 4.0) * 3.2)
	return Vector2(row * 1.6 + float(k % 2) * 0.6, (float(k) - n / 2.0) * 1.3)


## Steps the battle with the scripted AI until one side has no fighting units.
static func run(w: World, max_ticks: int, opts := [{}, {}]) -> Dictionary:
	var start := _value(w)
	var winner := -1
	for t in max_ticks:
		if t % AI_EVERY == 0:
			script_ai(w, opts)
		w.step()
		var v := _alive_value(w)
		if v[0] == 0 or v[1] == 0:
			break
	var left := _value(w)
	var frac := [float(left[0]) / maxf(1.0, start[0]), float(left[1]) / maxf(1.0, start[1])]
	if left[0] > 0 and left[1] == 0:
		winner = 0
	elif left[1] > 0 and left[0] == 0:
		winner = 1
	elif absf(frac[0] - frac[1]) > 0.05:
		winner = 0 if frac[0] > frac[1] else 1
	return {"winner": winner, "value": frac, "ticks": w.tick, "hash": w.state_hash(), "world": w}


## Cost-weighted HP per side (fighting units only, ground effects excluded).
static func _value(w: World) -> Array:
	var v := [0, 0]
	for e in w.entities():
		if e.is_unit() and e.owner >= 0 and e.owner < 2 and not _is_effect(w, e):
			v[e.owner] += cost(w.data, e.type_id) * e.hp * 100 / maxi(1, w.max_hp(e))
	return v


static func _alive_value(w: World) -> Array:
	var v := [0, 0]
	for e in w.entities():
		if e.is_unit() and e.owner >= 0 and e.owner < 2 and not _is_effect(w, e):
			v[e.owner] += 1
	return v


static func _is_effect(w: World, e: Entity) -> bool:
	return (w.data.units[e.type_id] as GameData.UnitDef).has_tag("ground_effect")


## Simple scripted AI: idle units attack-move at the enemy; every ability
## that autocast does not cover is used when it obviously applies (charges
## on the nearest enemy in range, self bursts when enemies hug the caster,
## ground effects on the nearest enemy, self buffs when enemies are near).
static func script_ai(w: World, opts := [{}, {}]) -> void:
	for u in w.entities():
		if not u.is_unit() or u.owner < 0 or u.owner > 1 or _is_effect(w, u):
			continue
		if u.order == Entity.Order.CAST:
			continue
		var o: Dictionary = opts[u.owner]
		if o.get("no_ai", false):
			continue
		if o.get("kite", false) and _kite(w, u):
			continue
		if o.has("focus") and _focus(w, u, o["focus"]):
			continue
		if u.ability_state != null:
			for ab in w.abilities.abilities_of(u):
				if _try_cast(w, u, ab):
					break
		if w.data.attack_def(u.type_id) == null or (w.data.units[u.type_id] as GameData.UnitDef).attack_damage <= 0:
			_follow(w, u)
			continue
		if u.order == Entity.Order.IDLE:
			var foe := _nearest_enemy(w, u, 1000.0)
			if foe != null:
				w.issue(Command.attack_move(w.tick, u.owner, [u.id] as Array[int], foe.position))


static func _try_cast(w: World, u: Entity, ab: String) -> bool:
	var a: GameData.AbilityDef = w.abilities.def(ab)
	if a == null or a.kind != "target" or a.toggle or w.abilities.autocast_on(u, ab):
		return false
	if not w.abilities.ready_error(u, ab).is_empty():
		return false
	var hits_enemy := false
	for f in a.effects:
		if f.affects == "enemy" or f.type == "summon":
			hits_enemy = true
	var reach := Fixed.to_float(a.range) if a.target != "self" else Fixed.to_float(a.radius)
	if a.target == "self" and not hits_enemy:
		# Self or ally buff: when an enemy is within 6.
		reach = 6.0
	var foe := _nearest_enemy(w, u, reach + Fixed.to_float(u.radius) + 0.5)
	if foe == null:
		return false
	match a.target:
		"unit":
			w.issue(Command.cast(w.tick, u.owner, [u.id] as Array[int], ab, foe.id))
		"point":
			w.issue(Command.cast(w.tick, u.owner, [u.id] as Array[int], ab, -1, foe.position))
		_:
			w.issue(Command.cast(w.tick, u.owner, [u.id] as Array[int], ab))
	return true


static func _nearest_enemy(w: World, u: Entity, reach: float) -> Entity:
	var best: Entity = null
	var best_d := Fixed.from_float(reach)
	for e in w.entities():
		if e.owner == u.owner or e.owner < 0 or not e.is_unit() or _is_effect(w, e) or e.burrowed or e.hidden:
			continue
		var d := Fixed.dist(u.position, e.position)
		if d <= best_d:
			best = e
			best_d = d
	return best


## Ranged units step 2.5 back from melee enemies within 1.5 (stutter-step:
## only between shots, so the cooldown keeps running).
static func _kite(w: World, u: Entity) -> bool:
	var ud: GameData.UnitDef = w.data.units[u.type_id]
	if not ud.is_ranged() or u.windup_timer > 0:
		return false
	if u.order == Entity.Order.MOVE:
		return true
	for e in w.entities():
		if e.owner == u.owner or e.owner < 0 or not e.is_unit() or _is_effect(w, e):
			continue
		var ed: GameData.UnitDef = w.data.units[e.type_id]
		if ed.is_ranged() or ed.attack_damage <= 0 or e.air:
			continue
		var d := Fixed.dist(u.position, e.position)
		if d - u.radius - e.radius < Fixed.from_float(1.5) and d > 0:
			var away := u.position + (u.position - e.position) * Fixed.from_float(2.5) / d
			w.issue(Command.move(w.tick, u.owner, [u.id] as Array[int], away))
			return true
	return false


## Focus fire. `focus` "*": each unit finishes the weakest enemy within its
## reach before picking another (bursts through heals). Any other value:
## everyone attacks the nearest enemy of that type while one lives.
static func _focus(w: World, u: Entity, focus: String) -> bool:
	if w.data.attack_def(u.type_id) == null:
		return false
	if focus == "*":
		# Finish the weakest enemy within reach (range + 1.5), keep it until dead.
		var reach := (w.data.attack_def(u.type_id) as GameData.UnitDef).attack_range + Fixed.from_float(1.5)
		var weak: Entity = null
		for e in w.entities():
			if e.owner == u.owner or e.owner < 0 or not e.is_unit() or not w.can_attack(u, e):
				continue
			if Fixed.dist(u.position, e.position) - u.radius - e.radius > reach:
				continue
			if weak == null or e.hp < weak.hp or (e.hp == weak.hp and e.id < weak.id):
				weak = e
		if weak == null:
			return false
		if u.order == Entity.Order.ATTACK and w.get_entity(u.target_id) != null:
			return true
		if u.attack_target != weak.id:
			w.issue(Command.attack(w.tick, u.owner, [u.id] as Array[int], weak.id))
		return true
	if u.order == Entity.Order.ATTACK:
		return true
	var best: Entity = null
	var best_d := 0
	for e in w.entities():
		if e.owner != u.owner and e.owner >= 0 and e.type_id == focus and w.can_attack(u, e):
			var d := Fixed.dist(u.position, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	if best == null:
		return false
	w.issue(Command.attack(w.tick, u.owner, [u.id] as Array[int], best.id))
	return true


## Unarmed supports keep 1.5 behind the nearest own fighter.
static func _follow(w: World, u: Entity) -> void:
	var best: Entity = null
	var best_d := 0
	for e in w.entities():
		if e.owner != u.owner or not e.is_unit() or e == u or _is_effect(w, e):
			continue
		if (w.data.units[e.type_id] as GameData.UnitDef).attack_damage <= 0:
			continue
		var d := Fixed.dist(u.position, e.position)
		if best == null or d < best_d:
			best = e
			best_d = d
	if best == null or best_d < Fixed.from_float(2.5) or u.order == Entity.Order.MOVE:
		return
	var back := Fixed.from_float(-1.5 if u.owner == 0 else 1.5)
	w.issue(Command.move(w.tick, u.owner, [u.id] as Array[int], best.position + Vector2i(back, 0)))
