## Item and shop definitions (data/items, the "shop" block of buildings):
## parsing into integer sim units, reference checks and tooltip text. The
## runtime (inventories, ground items, shop stock) is sim/inventory.gd.
## Schema validation is tools/validate.py's job; this checks what the sim
## depends on.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")

## Inventory size on the hero card (2 x 3).
const MAX_SLOTS := 6
const RARITIES: Array[String] = ["common", "uncommon", "rare", "epic", "relic"]
const SLOT_KINDS: Array[String] = ["hand", "body", "charm", "consumable", "passive", "artifact"]
const ON_DEATH: Array[String] = ["drop", "keep", "destroy"]
## Data stat names (schema) -> what they feed.
const ATTR_STATS := {"strength": "str", "agility": "agi", "intelligence": "int"}
const STAT_KEYS: Array[String] = ["strength", "agility", "intelligence", "damage", "armor", "hp", "mana",
	"hp_regen", "mana_regen", "move_speed", "attack_speed", "vision", "aura_radius"]
const DEFAULT_SELL_PERCENT := 50


class ItemDef:
	var id: String
	var name: String
	var description: String = ""
	## Raw tooltip with {placeholders}; Items.tooltip() fills them in.
	var tooltip: String = ""
	var icon: String = ""
	## "#rrggbb", the item's iconic colour; school = theme family.
	var icon_color: String = "#ffffff"
	var school: String = ""
	var rarity: String = "common"
	## One of SLOT_KINDS (what it is; any open slot holds any kind).
	var slot: String = "charm"
	var cost: Dictionary = {}
	## Hero level needed to buy, pick up or receive it.
	var level: int = 1
	var unique := false
	var stackable := false
	## Charges of a fresh copy (0 = no charges) and the most one stack holds.
	var charges: int = 0
	var max_stack: int = 1
	var keep_empty := false
	var cooldown_ticks: int = 0
	var cooldown_group: String = ""
	## "drop" | "keep" | "destroy" when the carrier dies.
	var on_death: String = "drop"
	var droppable := true
	var sellable := true
	## Data stats as written (display, tooltips).
	var stats: Dictionary = {}
	# Stats in sim units, added flat before every percent modifier.
	## "str" / "agi" / "int" -> milli-points (fed to HeroDef.derived).
	var attr_milli: Dictionary = {}
	var damage: int = 0
	var armor: int = 0
	var hp: int = 0
	var mana: int = 0
	## Milli-HP / milli-mana per second.
	var hp_regen_milli: int = 0
	var mana_regen_milli: int = 0
	## Fixed-point speed per tick.
	var speed: int = 0
	var attack_speed_pct: int = 0
	## Fixed-point world units.
	var vision: int = 0
	var aura_radius: int = 0
	## Ability cast by Use Item ("" = none), and abilities granted while carried.
	var active: String = ""
	var abilities: Array[String] = []
	var on_hit: Array[String] = []
	## Instant use effects (data "use"): "str"/"agi"/"int" milli-points,
	## "xp", "levels", "teleport" ("home"), "delay_ticks". Empty = none.
	var use: Dictionary = {}
	## Resurrect charm: HP percent on revival (0 = not one) and the delay.
	var reincarnate_pct: int = 0
	var reincarnate_ticks: int = 0

	func is_usable() -> bool:
		return not active.is_empty() or not use.is_empty()

	## Every ability the carrier owns while holding this, in data order.
	func granted() -> Array[String]:
		var out: Array[String] = []
		if not active.is_empty():
			out.append(active)
		for a in abilities + on_hit:
			if not out.has(a):
				out.append(a)
		return out

	## Cooldown group (items in one group share a cooldown on the carrier).
	func group() -> String:
		return cooldown_group if not cooldown_group.is_empty() else id


## A shop building's trade rules and shelf.
class ShopDef:
	## Fixed-point reach from the building's edge to the hero's body.
	var range: int = 0
	var sell_pct: int = DEFAULT_SELL_PERCENT
	var buys := true
	## [{"item", "count", "restock_ticks", "price" (cost dict, {} = item cost), "requires": [building ids]}]
	var stock: Array[Dictionary] = []

	func entry(item_id: String) -> Dictionary:
		for e in stock:
			if e["item"] == item_id:
				return e
		return {}


static func add_item(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.items.has(id):
		data.errors.append("%s: duplicate item id '%s'" % [path, id])
		return
	var it := ItemDef.new()
	it.id = id
	it.name = str(d.get("name", id))
	it.description = str(d.get("description", ""))
	it.tooltip = str(d.get("tooltip", ""))
	it.icon = str(d.get("icon", ""))
	it.icon_color = str(d.get("icon_color", "#ffffff"))
	it.school = str(d.get("school", ""))
	it.rarity = _pick(d, "rarity", "common", RARITIES, path, data)
	it.slot = _pick(d, "slot", "charm", SLOT_KINDS, path, data)
	it.on_death = _pick(d, "on_death", "drop", ON_DEATH, path, data)
	it.cost = _cost(d.get("cost", {}), path, data)
	it.level = clampi(int(_num(d, "level", 1.0, path, data)), 1, 100)
	it.unique = bool(d.get("unique", false))
	it.stackable = bool(d.get("stackable", false))
	it.charges = int(_num(d, "charges", 0.0, path, data))
	it.max_stack = maxi(maxi(1, it.charges), int(_num(d, "max_stack", 1.0, path, data)))
	it.keep_empty = bool(d.get("keep_empty", false))
	it.cooldown_ticks = _ticks(_num(d, "cooldown", 0.0, path, data))
	it.cooldown_group = str(d.get("cooldown_group", ""))
	it.droppable = bool(d.get("droppable", true))
	it.sellable = bool(d.get("sellable", true))
	if it.stackable and it.charges <= 0:
		data.errors.append("%s: stackable item '%s' needs charges" % [path, id])
	var st: Variant = d.get("stats", {})
	if st is Dictionary:
		for k: String in st:
			if not STAT_KEYS.has(k) or not (st[k] is float or st[k] is int):
				data.errors.append("%s: unknown or non-numeric stat '%s'" % [path, k])
				continue
			it.stats[k] = st[k]
			var v := float(st[k])
			if ATTR_STATS.has(k):
				it.attr_milli[ATTR_STATS[k]] = int(roundf(v * 1000.0))
		it.damage = int(it.stats.get("damage", 0))
		it.armor = int(it.stats.get("armor", 0))
		it.hp = int(it.stats.get("hp", 0))
		it.mana = int(it.stats.get("mana", 0))
		it.hp_regen_milli = int(roundf(float(it.stats.get("hp_regen", 0.0)) * 1000.0))
		it.mana_regen_milli = int(roundf(float(it.stats.get("mana_regen", 0.0)) * 1000.0))
		it.speed = _signed_speed(float(it.stats.get("move_speed", 0.0)))
		it.attack_speed_pct = int(it.stats.get("attack_speed", 0))
		it.vision = Fixed.from_float(float(it.stats.get("vision", 0.0)))
		it.aura_radius = Fixed.from_float(float(it.stats.get("aura_radius", 0.0)))
	it.active = str(d.get("active", ""))
	it.abilities = _str_list(d.get("abilities", []))
	it.on_hit = _str_list(d.get("on_hit", []))
	var use: Variant = d.get("use", {})
	if use is Dictionary:
		for k: String in ATTR_STATS:
			if use.has(k):
				it.use[ATTR_STATS[k]] = int(_num(use, k, 0.0, path, data)) * 1000
		for k in ["xp", "levels"]:
			if use.has(k):
				it.use[k] = int(_num(use, k, 0.0, path, data))
		if use.has("teleport"):
			it.use["teleport"] = str(use["teleport"])
			it.use["delay_ticks"] = _ticks(_num(use, "delay", 0.0, path, data))
	var rein: Variant = d.get("reincarnate")
	if rein is Dictionary:
		it.reincarnate_pct = clampi(int(_num(rein, "hp_percent", 50.0, path, data)), 1, 100)
		it.reincarnate_ticks = _ticks(_num(rein, "delay", 0.0, path, data))
	if it.reincarnate_pct > 0 and it.charges <= 0:
		data.errors.append("%s: reincarnate item '%s' needs charges" % [path, id])
	data.items[id] = it


static func parse_shop(v: Variant, path: String, data: GameData) -> ShopDef:
	var s := ShopDef.new()
	if not v is Dictionary:
		data.errors.append("%s: shop must be an object" % path)
		return s
	s.range = Fixed.from_float(_num(v, "range", 6.0, path, data))
	s.sell_pct = clampi(int(_num(v, "sell_percent", DEFAULT_SELL_PERCENT, path, data)), 0, 100)
	s.buys = bool(v.get("buys", true))
	var stock: Variant = v.get("stock", [])
	for e: Variant in (stock if stock is Array else []):
		if not e is Dictionary or not e.has("item"):
			data.errors.append("%s: shop stock entries need an item" % path)
			continue
		var price: Dictionary = _cost(e["price"], path, data) if e.has("price") else {}
		s.stock.append({"item": str(e["item"]), "count": maxi(1, int(_num(e, "count", 1.0, path, data))),
			"restock_ticks": _ticks(_num(e, "restock", 0.0, path, data)), "price": price,
			"requires": _str_list(e.get("requires", []))})
	return s


static func validate_refs(data: GameData) -> void:
	for it: ItemDef in data.items.values():
		for ab in it.granted():
			if not data.abilities.has(ab):
				data.errors.append("item '%s': unknown ability '%s'" % [it.id, ab])
		if not it.active.is_empty() and data.abilities.has(it.active) \
				and (data.abilities[it.active] as GameData.AbilityDef).kind != "target":
			data.errors.append("item '%s': active ability '%s' must be kind target" % [it.id, it.active])
	for b: GameData.BuildingDef in data.buildings.values():
		if b.shop == null:
			continue
		for e: Dictionary in (b.shop as ShopDef).stock:
			if not data.items.has(e["item"]):
				data.errors.append("building '%s': shop sells unknown item '%s'" % [b.id, e["item"]])


## Tooltip with every {placeholder} filled from the item's stats, use and
## fields (charges, cooldown, level, max_stack, delay, hp_percent).
static func tooltip(it: ItemDef, text: String = "") -> String:
	var out := it.tooltip if text.is_empty() else text
	var vals := {}
	for k: String in it.stats:
		vals[k] = it.stats[k]
	for k: String in ATTR_STATS:
		if it.use.has(ATTR_STATS[k]):
			vals[k] = it.use[ATTR_STATS[k]] / 1000
	for k in ["xp", "levels"]:
		if it.use.has(k):
			vals[k] = it.use[k]
	if it.use.has("delay_ticks"):
		vals["delay"] = float(it.use["delay_ticks"]) / Fixed.TICK_RATE
	if it.reincarnate_pct > 0:
		vals["hp_percent"] = it.reincarnate_pct
		vals["delay"] = float(it.reincarnate_ticks) / Fixed.TICK_RATE
	vals["charges"] = it.charges
	vals["max_stack"] = it.max_stack
	vals["level"] = it.level
	vals["cooldown"] = float(it.cooldown_ticks) / Fixed.TICK_RATE
	for k: String in vals:
		out = out.replace("{%s}" % k, _fmt(vals[k]))
	return out


static func _fmt(v: Variant) -> String:
	if v is float and not is_equal_approx(v, roundf(v)):
		return ("%.2f" % v).rstrip("0")
	return str(int(v))


## Like Fixed.speed_per_tick, but items may also slow (negative values).
static func _signed_speed(units_per_second: float) -> int:
	var s := Fixed.speed_per_tick(absf(units_per_second))
	return -s if units_per_second < 0.0 else s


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


static func _cost(v: Variant, path: String, data: GameData) -> Dictionary:
	var out := {}
	if not v is Dictionary:
		data.errors.append("%s: cost must be an object" % path)
		return out
	for k: Variant in v:
		if not (v[k] is float or v[k] is int) or float(v[k]) < 0.0:
			data.errors.append("%s: cost.%s must be a non-negative integer" % [path, k])
			continue
		out[str(k)] = int(v[k])
	return out


static func _ticks(seconds: float) -> int:
	return 0 if seconds <= 0.0 else Fixed.seconds_to_ticks(seconds)


static func _str_list(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x: Variant in v:
			out.append(str(x))
	return out
