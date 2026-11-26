## Pickup and loot table definitions (data/loot, data/loot_tables): parsing
## into integer sim units, reference checks and tooltip text. The runtime
## (drops, pickups on the ground, consumption) is sim/loot.gd.
##
## Buff pickups (meat over time, resin, spore) also become a hidden passive
## ability with the pickup's id, so their effect is an ordinary buff: the
## existing derived-stat, stacking and anti-sustain healing rules apply, and
## the client sees them in abilities.buffs_of(). No unit owns these abilities.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")

const KINDS: Array[String] = ["meat", "poison", "xp", "nectar", "resin", "spore", "crystal"]
const RARITIES: Array[String] = ["common", "uncommon", "rare", "epic"]
const DEFAULT_DESPAWN := 60.0
const DEFAULT_MAGNET := 1.0
const DEFAULT_HIT_DURATION := 3.0


class PickupDef:
	var id: String
	var name: String
	var description: String = ""
	## Raw tooltip with {placeholders}; LootDefs.tooltip() fills them in.
	var tooltip: String = ""
	var icon: String = ""
	var icon_color: String = "#ffffff"
	## Model size on the ground (client only).
	var scale: float = 1.0
	var kind: String = "meat"
	var rarity: String = "common"
	## Data values as written (tooltips, client).
	var amount: float = 0.0
	var duration: float = 0.0
	## Kind-specific sim numbers: HP / XP / mana / minerals / armor / speed
	## percent / venom milli-HP per tick.
	var amount_int: int = 0
	var duration_ticks: int = 0
	var food: int = 0
	## poison: attacks charged, the most a unit banks, and one hit's burn.
	var hits: int = 0
	var max_hits: int = 0
	var hit_ticks: int = 0
	var stacks := false
	var max_stacks: int = 1
	var weight: int = 1
	var despawn_ticks: int = 0
	## Fixed-point reach from the picker's body.
	var magnet: int = 0
	var heroes_only := false
	## Hidden ability carrying the effect ("" for instant kinds): the buff on
	## the picker, or for poison the burn laid on each charged hit.
	var ability: String = ""


class LootTableDef:
	var id: String
	## Matchers: unit ids, "tag:x", "tier:n", "camp:x", "cache:x".
	var matchers: Array[String] = []
	var priority: int = 0
	## [{"pickup", "chance" (percent), "count"}], each rolled once.
	var drops: Array[Dictionary] = []
	## Weighted picks: rolls, [{"pickup", "weight"}], and the weight of nothing.
	var pool_rolls: int = 0
	var pool: Array[Dictionary] = []
	var nothing_weight: int = 0


static func add_pickup(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.pickups.has(id):
		data.errors.append("%s: duplicate pickup id '%s'" % [path, id])
		return
	var p := PickupDef.new()
	p.id = id
	p.name = str(d.get("name", id))
	p.description = str(d.get("description", ""))
	p.tooltip = str(d.get("tooltip", ""))
	p.icon = str(d.get("icon", ""))
	p.icon_color = str(d.get("icon_color", "#ffffff"))
	p.scale = _num(d, "scale", 1.0, path, data)
	p.kind = _pick(d, "kind", "meat", KINDS, path, data)
	p.rarity = _pick(d, "rarity", "common", RARITIES, path, data)
	p.amount = _num(d, "amount", 0.0, path, data)
	p.duration = _num(d, "duration", 0.0, path, data)
	p.duration_ticks = _ticks(p.duration)
	p.food = int(_num(d, "food", 0.0, path, data))
	p.hits = int(_num(d, "hits", 0.0, path, data))
	p.max_hits = maxi(p.hits, int(_num(d, "max_hits", p.hits, path, data)))
	p.hit_ticks = _ticks(_num(d, "hit_duration", DEFAULT_HIT_DURATION, path, data))
	p.stacks = bool(d.get("stacks", false))
	p.max_stacks = maxi(1, int(_num(d, "max_stacks", 5.0 if p.stacks else 1.0, path, data)))
	p.weight = maxi(1, int(_num(d, "weight", 1.0, path, data)))
	p.despawn_ticks = maxi(1, _ticks(_num(d, "despawn", DEFAULT_DESPAWN, path, data)))
	p.magnet = Fixed.from_float(_num(d, "magnet_radius", DEFAULT_MAGNET, path, data))
	p.heroes_only = str(d.get("picked_by", "any")) == "hero"
	p.amount_int = int(roundf(p.amount))
	if p.amount_int <= 0:
		data.errors.append("%s: pickup '%s' needs a positive amount" % [path, id])
	if p.kind == "poison" and p.hits <= 0:
		data.errors.append("%s: poison pickup '%s' needs hits" % [path, id])
	if p.kind in ["resin", "spore"] and p.duration_ticks <= 0:
		data.errors.append("%s: buff pickup '%s' needs a duration" % [path, id])
	if data.abilities.has(id):
		data.errors.append("%s: pickup id '%s' clashes with an ability id" % [path, id])
	var effect := _effect(p)
	if effect != null:
		var a := GameData.AbilityDef.new()
		a.id = id
		a.name = p.name
		a.description = p.description
		a.tooltip = p.tooltip
		a.kind = "passive"
		a.effects.append(effect)
		data.abilities[id] = a
		p.ability = id
	data.pickups[id] = p


## The buff a pickup lays (on the picker, or on a poisoned target), or null.
static func _effect(p: PickupDef) -> GameData.EffectDef:
	var f := GameData.EffectDef.new()
	f.affects = "self"
	f.stacks = p.stacks
	f.max_stacks = p.max_stacks
	f.duration_ticks = p.duration_ticks
	match p.kind:
		"meat":
			if p.duration_ticks <= 0:
				f.type = "heal"
				f.amount = p.amount_int
			else:
				f.type = "hot"
				f.dps_milli_per_tick = p.amount_int * 1000 / p.duration_ticks
		"resin":
			f.type = "stat_mod"
			f.stat = "armor"
			f.add_milli = int(roundf(p.amount * 1000.0))
		"spore":
			f.type = "stat_mod"
			f.stat = "speed"
			f.mul_pct = 100 + p.amount_int
		"poison":
			f.type = "dot"
			f.affects = "enemy"
			f.duration_ticks = p.hit_ticks
			f.dps_milli_per_tick = p.amount_int * 1000 / Fixed.TICK_RATE
		_:
			return null
	return f


static func add_table(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.loot_tables.has(id):
		data.errors.append("%s: duplicate loot table id '%s'" % [path, id])
		return
	var t := LootTableDef.new()
	t.id = id
	t.matchers = _str_list(d.get("for", []))
	t.priority = int(d.get("priority", 0)) if (d.get("priority", 0) is int or d.get("priority", 0) is float) else 0
	var drops: Variant = d.get("drops", [])
	for e: Variant in (drops if drops is Array else []):
		if e is Dictionary and e.has("pickup"):
			t.drops.append({"pickup": str(e["pickup"]), "chance": clampi(int(_num(e, "chance", 100.0, path, data)), 1, 100),
				"count": clampi(int(_num(e, "count", 1.0, path, data)), 1, 10)})
	var pool: Variant = d.get("pool")
	if pool is Dictionary:
		t.pool_rolls = clampi(int(_num(pool, "rolls", 1.0, path, data)), 1, 10)
		t.nothing_weight = int(_num(pool, "nothing_weight", 0.0, path, data))
		var entries: Variant = pool.get("pickups", [])
		for e: Variant in (entries if entries is Array else []):
			if e is Dictionary and e.has("pickup"):
				# Weight 0 = "use the pickup's own weight" (resolved in validate_refs).
				t.pool.append({"pickup": str(e["pickup"]), "weight": int(_num(e, "weight", 0.0, path, data))})
	data.loot_tables[id] = t


static func validate_refs(data: GameData) -> void:
	for t: LootTableDef in data.loot_tables.values():
		for e: Dictionary in t.drops:
			if not data.pickups.has(e["pickup"]):
				data.errors.append("loot table '%s': unknown pickup '%s'" % [t.id, e["pickup"]])
		for e: Dictionary in t.pool:
			if not data.pickups.has(e["pickup"]):
				data.errors.append("loot table '%s': unknown pickup '%s'" % [t.id, e["pickup"]])
			elif e["weight"] <= 0:
				e["weight"] = (data.pickups[e["pickup"]] as PickupDef).weight


## Tooltip (or `text`) with {amount}, {duration}, {food}, {hits}, {hit_duration} filled in.
static func tooltip(p: PickupDef, text: String = "") -> String:
	var out := p.tooltip if text.is_empty() else text
	var vals := {"amount": p.amount, "duration": p.duration, "food": p.food, "hits": p.hits,
		"hit_duration": float(p.hit_ticks) / Fixed.TICK_RATE}
	for k: String in vals:
		out = out.replace("{%s}" % k, _fmt(vals[k]))
	return out


static func _fmt(v: Variant) -> String:
	if v is float and not is_equal_approx(v, roundf(v)):
		return ("%.2f" % v).rstrip("0")
	return str(int(v))


static func _pick(d: Dictionary, key: String, fallback: String, allowed: Array[String], path: String, data: GameData) -> String:
	var v := str(d.get(key, fallback))
	if not allowed.has(v):
		data.errors.append("%s: '%s' must be one of %s" % [path, key, allowed])
		return fallback
	return v


static func _num(d: Dictionary, key: String, fallback: float, path: String, data: GameData) -> float:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if not (v is float or v is int) or float(v) < 0.0:
		data.errors.append("%s: '%s' must be a non-negative number" % [path, key])
		return fallback
	return float(v)


static func _ticks(seconds: float) -> int:
	return 0 if seconds <= 0.0 else Fixed.seconds_to_ticks(seconds)


static func _str_list(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x: Variant in v:
			out.append(str(x))
	return out
