## Item runtime (docs/ITEMS.md): hero and unit inventories, items on the
## ground, the item commands (pick up, drop, move, give, use, buy, sell),
## charges and shared cooldowns, shop stock and restocking, drops on death,
## resurrect charms and teleports.
##
## A hero's bag belongs to its HeroRecord (index in heroes.records), so it
## survives death and revive like levels and skills; special units with
## UnitDef.item_slots carry a bag by entity id. Items change stats only
## through heroes.stats() (the one derived-stat path: attributes first, then
## flat bonuses, then every percent modifier), and grant abilities through
## abilities.abilities_of(), so casting, cooldowns, auras and on-hit passives
## are the ability system's own.
##
## Deterministic: integer state, iterated in sorted key order and hashed.
## Queries never create state (a client asking about a hero must not change
## the hash).
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const Items = preload("items.gd")

## A hero picks up an item whose point is this close to its body.
const PICKUP_RANGE := Fixed.SCALE
## Two carriers trade items when their bodies are this close.
const GIVE_RANGE := Fixed.SCALE * 3 / 2
## Items dropped at one spot (death) spread on rings this far apart.
const DROP_SPACING := Fixed.SCALE * 3 / 4


## One item in a slot (or a stack of a stackable one).
class Stack:
	## Unique per world: lets the client follow an item between slots.
	var uid: int
	var item: String
	var charges: int = 0

	func hash_into(h) -> void:
		h.add_int(uid)
		h.add_str(item)
		h.add_int(charges)


class Bag:
	## Items.MAX_SLOTS entries, each a Stack or null.
	var slots: Array = []
	## Cooldown group -> ticks left.
	var cooldowns: Dictionary = {}
	## Permanent attribute milli-points from tomes ("str" / "agi" / "int").
	var tome_milli: Dictionary = {}
	## Ability ids this bag set on its carrier's ability state (to undo).
	var granted: Array[String] = []
	## Cached stat sum (derived from the slots; not state).
	var _bonus: Bonus = null

	func _init() -> void:
		slots.resize(Items.MAX_SLOTS)

	func hash_into(h) -> void:
		for s in slots:
			if s == null:
				h.add_int(0)
			else:
				(s as Stack).hash_into(h)
		for dict: Dictionary in [cooldowns, tome_milli]:
			var keys := dict.keys()
			keys.sort()
			h.add_int(keys.size())
			for k: String in keys:
				h.add_str(k)
				h.add_int(dict[k])
		h.add_int(granted.size())
		for g in granted:
			h.add_str(g)


## Everything a bag adds to its carrier, in sim units.
class Bonus:
	var attr_milli := {"str": 0, "agi": 0, "int": 0}
	var damage: int = 0
	var armor: int = 0
	var hp: int = 0
	var mana: int = 0
	## Milli-HP / milli-mana per second.
	var hp_regen_milli: int = 0
	var mana_regen_milli: int = 0
	## Fixed-point per tick.
	var speed: int = 0
	var attack_speed_pct: int = 0
	## Fixed-point world units.
	var vision: int = 0
	var aura_radius: int = 0


## An item lying on the ground (creep drops, deaths, dropped by a hero).
class GroundItem:
	var id: int
	var item: String
	var charges: int = 0
	var position := Vector2i.ZERO
	## Who or what dropped it: a creep type id, "death", "hero", "map".
	var source: String = ""

	func hash_into(h) -> void:
		h.add_int(id)
		h.add_str(item)
		h.add_int(charges)
		h.add_vec(position)
		h.add_str(source)


## The World (untyped: world.gd preloads this file). Weak, like combat.gd.
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef
## Hero record index -> Bag; carrier unit id -> Bag.
var _hero_bags: Dictionary = {}
var _unit_bags: Dictionary = {}
var _ground: Array[GroundItem] = []
var _next_ground_id := 1
var _next_uid := 1
## Unit id -> walking order that ends in a trade:
## {"kind": "pickup", "target": ground id, "pos"} or {"kind": "give", "target": unit id, "slot", "pos"}.
var _intents: Dictionary = {}
## Unit id -> slot whose active ability it was told to cast (charges come off it).
var _using: Dictionary = {}
## Shop building id -> [{"count", "timer"}] parallel to its stock (created on first trade).
var _shops: Dictionary = {}
## Delayed effects, in creation order: {"kind": "teleport", "unit", "ticks", "item"}
## or {"kind": "revive", "record", "pos", "ticks", "pct", "item"}.
var _pending: Array[Dictionary] = []


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


# --- Queries (client, tests and the other sim modules; never change state) ---

func def(item_id: String) -> Items.ItemDef:
	return world.data.items.get(item_id)


## Whether `e` can carry items at all (heroes, units with item_slots).
func has_inventory(e: Entity) -> bool:
	return capacity(e) > 0


## Open slots (the rest of the 6 are locked until the hero levels up).
func capacity(e: Entity) -> int:
	if e == null or not e.is_unit():
		return 0
	var r = world.heroes.record_of(e)
	if r != null:
		return world.heroes.item_slots(r)
	return mini(Items.MAX_SLOTS, (world.data.units[e.type_id] as GameData.UnitDef).item_slots)


## The carrier's 6 slots for the client: each {} (empty) or
## {"uid", "item", "charges", "cooldown", "cooldown_total", "usable", "locked"}.
## Locked slots (beyond capacity) are {"locked": true}.
func slots_of(e: Entity) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bag := _bag(e)
	var cap := capacity(e)
	for i in Items.MAX_SLOTS:
		var s: Stack = bag.slots[i] if bag != null else null
		if s == null:
			out.append({} if i < cap else {"locked": true})
			continue
		var d := def(s.item)
		out.append({"uid": s.uid, "item": s.item, "charges": s.charges, "usable": d.is_usable(),
			"cooldown": cooldown_left(e, i), "cooldown_total": _cooldown_of(d), "locked": i >= cap})
	return out


## Item id in `slot`, or "".
func item_in(e: Entity, slot: int) -> String:
	var s := _stack(_bag(e), slot)
	return s.item if s != null else ""


func charges_in(e: Entity, slot: int) -> int:
	var s := _stack(_bag(e), slot)
	return s.charges if s != null else 0


## Ticks until the item in `slot` (its cooldown group) can be used again.
func cooldown_left(e: Entity, slot: int) -> int:
	var bag := _bag(e)
	var s := _stack(bag, slot)
	return int(bag.cooldowns.get(def(s.item).group(), 0)) if s != null else 0


## Abilities the carrier owns through its items (slot order, no duplicates).
## Actives of items that have run out of charges are not owned.
func granted_abilities(e: Entity) -> Array[String]:
	var out: Array[String] = []
	var bag := _bag(e)
	if bag == null:
		return out
	for s in bag.slots:
		if s == null:
			continue
		var d := def(s.item)
		for ab in d.granted():
			if ab == d.active and d.charges > 0 and s.charges <= 0:
				continue
			if not out.has(ab):
				out.append(ab)
	return out


## For the spell area: [{"ability", "slot", "item"}] for every castable item
## ability, in slot order (hotkeys are the client's choice).
func item_spells(e: Entity) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bag := _bag(e)
	if bag == null:
		return out
	for i in Items.MAX_SLOTS:
		var s: Stack = bag.slots[i]
		if s != null and not def(s.item).active.is_empty():
			out.append({"ability": def(s.item).active, "slot": i, "item": s.item})
	return out


## The flat stat sum of the carrier's items and tomes, or null (none).
func bonus_of(e: Entity) -> Bonus:
	var bag := _bag(e)
	if bag == null:
		return null
	if bag._bonus == null:
		bag._bonus = _sum(bag)
	return bag._bonus


## A stat for the client's tooltips: "vision" or "aura_radius" (fixed-point).
func stat(e: Entity, name: String) -> int:
	var b := bonus_of(e)
	if b == null:
		return 0
	match name:
		"vision":
			return b.vision
		"aura_radius":
			return b.aura_radius
	return 0


## Permanent attribute points from tomes: {"str", "agi", "int"} (whole points).
func tome_attributes(e: Entity) -> Dictionary:
	var bag := _bag(e)
	var out := {"str": 0, "agi": 0, "int": 0}
	if bag != null:
		for k: String in bag.tome_milli:
			out[k] = bag.tome_milli[k] / 1000
	return out


## Items on the ground, in id order. Treat as read-only.
func ground_items() -> Array[GroundItem]:
	return _ground


func ground_item(id: int) -> GroundItem:
	for g in _ground:
		if g.id == id:
			return g
	return null


## A shop's shelf for the client: [{"item", "count", "max", "price", "restock_left",
## "restock_total", "requires", "locked" (missing requirements for `player`)}].
func shop_stock(b: Entity, player: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var shop := _shop_def(b)
	if shop == null:
		return out
	var st: Array = _shops.get(b.id, [])
	for i in shop.stock.size():
		var e: Dictionary = shop.stock[i]
		var count: int = st[i]["count"] if not st.is_empty() else e["count"]
		var timer: int = st[i]["timer"] if not st.is_empty() else 0
		out.append({"item": e["item"], "count": count, "max": e["count"], "price": _price(shop, e["item"]),
			"restock_left": timer, "restock_total": e["restock_ticks"], "requires": e["requires"],
			"locked": player >= 0 and not _missing(player, e["requires"]).is_empty()})
	return out


func is_shop(b: Entity) -> bool:
	return _shop_def(b) != null


## What selling `slot` at `shop` pays (0 when the shop does not buy it).
func sell_value(e: Entity, slot: int, shop: Entity) -> Dictionary:
	var s := _stack(_bag(e), slot)
	var sd := _shop_def(shop)
	if s == null or sd == null or not sd.buys or not def(s.item).sellable:
		return {}
	return _refund(sd, s)


## Why `e` may not take `item_id` right now, or "" (level, unique, room).
func receive_error(e: Entity, item_id: String, charges: int = -1) -> String:
	var d := def(item_id)
	if d == null:
		return "unknown item"
	if not has_inventory(e):
		return "this unit cannot carry items"
	var r = world.heroes.record_of(e)
	if r != null and r.level < d.level:
		return "requires hero level %d" % d.level
	var bag := _bag(e)
	if bag == null:
		return "" if capacity(e) > 0 else "inventory full"
	if d.unique and not d.stackable and _find(bag, item_id) >= 0:
		return "only one %s per hero" % d.name
	if not _room(bag, capacity(e), d, d.charges if charges < 0 else charges):
		return "inventory full"
	return ""


## Filled-in tooltip of an item (placeholders resolved).
func tooltip(item_id: String) -> String:
	var d := def(item_id)
	return Items.tooltip(d) if d != null else ""


# --- Hooks from the World and the other modules ---

## world.spawn_item_drop: puts an item on the ground (creep drop tables, map
## items, scripted rewards). `charges` -1 = a fresh copy. Returns its id, or
## -1 for an unknown item (map and drop data are external input).
func spawn_ground(item_id: String, pos: Vector2i, charges: int = -1, source: String = "map") -> int:
	var d := def(item_id)
	if d == null:
		return -1
	var g := GroundItem.new()
	g.id = _next_ground_id
	_next_ground_id += 1
	g.item = item_id
	g.charges = d.charges if charges < 0 else charges
	g.position = pos
	g.source = source
	_ground.append(g)
	world._event("item_dropped", {"pickup": g.id, "item": item_id, "pos": pos, "source": source,
		"charges": g.charges})
	return g.id


## world.spawn_unit, after abilities.on_spawn: a (re)spawned carrier gets its
## items' abilities on its fresh ability state.
func on_spawn(e: Entity) -> void:
	var bag := _bag(e)
	if bag != null:
		bag.granted.clear()
		_sync(e, bag)


## heroes.on_death, while the record still knows its entity: a resurrect
## charm brings the hero back, everything else follows its on_death rule.
func on_hero_death(r, victim: Entity) -> void:
	var bag: Bag = _hero_bags.get(world.heroes.records.find(r))
	if bag == null:
		return
	var revive := -1
	for i in Items.MAX_SLOTS:
		var s: Stack = bag.slots[i]
		if s != null and def(s.item).reincarnate_pct > 0 and s.charges > 0:
			revive = i
			break
	if revive >= 0:
		var s: Stack = bag.slots[revive]
		var d := def(s.item)
		_spend(bag, revive)
		_pending.append({"kind": "revive", "record": world.heroes.records.find(r), "pos": victim.position,
			"ticks": maxi(1, d.reincarnate_ticks), "pct": d.reincarnate_pct, "item": d.id})
		world._event("item_used", {"hero": victim.id, "player": victim.owner, "item": d.id, "slot": revive,
			"charges": _charges_after(bag, revive), "target": -1, "pos": victim.position})
		# The hero never really fell: it keeps everything it carries.
		return
	_drop_on_death(bag, victim)


# --- Commands ---

func apply_command(cmd) -> void:
	var units: Array[Entity] = world._commandable_units(cmd)
	if units.is_empty():
		return
	var u: Entity = units[0]
	if not has_inventory(u):
		world._reject(cmd, "this unit cannot carry items")
		return
	match cmd.type:
		Command.Type.ITEM_PICKUP:
			_cmd_pickup(cmd, u)
		Command.Type.ITEM_DROP:
			_cmd_drop(cmd, u)
		Command.Type.ITEM_MOVE:
			_cmd_move(cmd, u)
		Command.Type.ITEM_GIVE:
			_cmd_give(cmd, u)
		Command.Type.ITEM_USE:
			_cmd_use(cmd, u)
		Command.Type.ITEM_BUY:
			_cmd_buy(cmd, u)
		Command.Type.ITEM_SELL:
			_cmd_sell(cmd, u)


func _cmd_pickup(cmd, u: Entity) -> void:
	var g := ground_item(cmd.target_id)
	if g == null:
		world._reject(cmd, "no item there")
		return
	var reason := receive_error(u, g.item, g.charges)
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	if _near_point(u, g.position):
		_take_ground(u, g)
		return
	_walk(u, g.position)
	_intents[u.id] = {"kind": "pickup", "target": g.id, "pos": g.position}


func _cmd_drop(cmd, u: Entity) -> void:
	var bag := _bag(u)
	var s := _stack(bag, cmd.slot)
	if s == null:
		world._reject(cmd, "no item in that slot")
	elif not def(s.item).droppable:
		world._reject(cmd, "this item cannot be dropped")
	else:
		_remove(u, bag, cmd.slot)
		_put_ground(s.item, s.charges, u.position, "hero", u.id)


func _cmd_move(cmd, u: Entity) -> void:
	var bag := _bag(u)
	var cap := capacity(u)
	var s := _stack(bag, cmd.slot)
	if s == null:
		world._reject(cmd, "no item in that slot")
		return
	if cmd.slot_to < 0 or cmd.slot_to >= cap:
		world._reject(cmd, "that slot is locked")
		return
	if cmd.slot_to == cmd.slot:
		return
	var other: Stack = bag.slots[cmd.slot_to]
	var d := def(s.item)
	if other != null and other.item == s.item and d.stackable and other.charges < d.max_stack:
		var moved := mini(s.charges, d.max_stack - other.charges)
		other.charges += moved
		s.charges -= moved
		if s.charges <= 0:
			bag.slots[cmd.slot] = null
	else:
		bag.slots[cmd.slot] = other
		bag.slots[cmd.slot_to] = s
	world._event("item_moved", {"hero": u.id, "player": u.owner, "from": cmd.slot, "to": cmd.slot_to})


func _cmd_give(cmd, u: Entity) -> void:
	var bag := _bag(u)
	var s := _stack(bag, cmd.slot)
	var to: Entity = world.get_entity(cmd.target_id)
	if s == null:
		world._reject(cmd, "no item in that slot")
		return
	if not def(s.item).droppable:
		world._reject(cmd, "this item cannot be given away")
		return
	if to == null or to == u or not _allied(u.owner, to.owner) or to.hidden:
		world._reject(cmd, "give items to an allied hero")
		return
	var reason := receive_error(to, s.item, s.charges)
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	if _near_unit(u, to):
		_give(u, cmd.slot, to)
		return
	_walk(u, to.position)
	_intents[u.id] = {"kind": "give", "target": to.id, "slot": cmd.slot, "pos": to.position}


func _cmd_use(cmd, u: Entity) -> void:
	var bag := _bag(u)
	var s := _stack(bag, cmd.slot)
	if s == null:
		world._reject(cmd, "no item in that slot")
		return
	var d := def(s.item)
	var reason := ""
	if not d.is_usable():
		reason = "this item has no use"
	elif d.charges > 0 and s.charges <= 0:
		reason = "no charges left"
	elif int(bag.cooldowns.get(d.group(), 0)) > 0:
		reason = "item is on cooldown"
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	if not d.active.is_empty():
		# The cast is an ordinary ability order (range, windup, validation);
		# the charge and the shared cooldown are taken when it fires.
		_using[u.id] = cmd.slot
		world._apply(Command.cast(cmd.tick, cmd.player, [u.id] as Array[int], d.active, cmd.target_id,
			cmd.target_pos, cmd.queued))
		return
	if d.use.has("teleport") and _home(u) == null:
		world._reject(cmd, "no hive or nest to return to")
		return
	var before := _maxes(u)
	_start_cooldown(u, bag, d, d.cooldown_ticks)
	_spend(bag, cmd.slot)
	world._event("item_used", {"hero": u.id, "player": u.owner, "item": d.id, "slot": cmd.slot,
		"charges": _charges_after(bag, cmd.slot), "target": -1, "pos": u.position})
	_apply_use(u, bag, d)
	_after_change(u, bag, before)


func _cmd_buy(cmd, u: Entity) -> void:
	var shop: Entity = world.get_entity(cmd.target_id)
	var reason := _shop_error(cmd.player, u, shop)
	var sd := _shop_def(shop)
	var idx := -1
	if reason.is_empty():
		for i in sd.stock.size():
			if sd.stock[i]["item"] == cmd.type_id:
				idx = i
		if idx < 0:
			reason = "not sold here"
	if reason.is_empty():
		var missing := _missing(cmd.player, sd.stock[idx]["requires"])
		if not missing.is_empty():
			reason = "requires %s" % world.data.buildings[missing[0]].name
		elif _shelf(shop, sd)[idx]["count"] <= 0:
			reason = "out of stock"
		else:
			reason = receive_error(u, cmd.type_id)
	var price := _price(sd, cmd.type_id) if reason.is_empty() else {}
	if reason.is_empty() and not world._can_afford(cmd.player, price):
		reason = "not enough resources"
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	world._pay(cmd.player, price)
	var slot_state: Dictionary = _shelf(shop, sd)[idx]
	slot_state["count"] -= 1
	if int(slot_state["timer"]) <= 0 and int(sd.stock[idx]["restock_ticks"]) > 0:
		slot_state["timer"] = sd.stock[idx]["restock_ticks"]
	var slot := _add(u, cmd.type_id, def(cmd.type_id).charges)
	world._event("item_bought", {"hero": u.id, "player": u.owner, "item": cmd.type_id, "shop": shop.id,
		"slot": slot, "cost": price, "stock": slot_state["count"]})


func _cmd_sell(cmd, u: Entity) -> void:
	var shop: Entity = world.get_entity(cmd.target_id)
	var reason := _shop_error(cmd.player, u, shop)
	var bag := _bag(u)
	var s := _stack(bag, cmd.slot)
	if reason.is_empty():
		if s == null:
			reason = "no item in that slot"
		elif not _shop_def(shop).buys:
			reason = "this shop does not buy items"
		elif not def(s.item).sellable:
			reason = "this item cannot be sold"
	if not reason.is_empty():
		world._reject(cmd, reason)
		return
	var refund := _refund(_shop_def(shop), s)
	_remove(u, bag, cmd.slot)
	world.add_resources(cmd.player, refund)
	world._event("item_sold", {"hero": u.id, "player": u.owner, "item": s.item, "shop": shop.id,
		"slot": cmd.slot, "refund": refund})


# --- Per tick (after abilities.tick: deaths and casts of this tick are known) ---

func tick() -> void:
	# Count down first: a cooldown started this tick stays full, in step with
	# the ability cooldowns it mirrors (abilities.tick counts those first too).
	for bag: Bag in _all_bags():
		for k: String in bag.cooldowns.keys():
			bag.cooldowns[k] -= 1
			if bag.cooldowns[k] <= 0:
				bag.cooldowns.erase(k)
	_scan_events()
	_follow_intents()
	_run_pending()
	_restock()


## Casts of item actives spend their charge and start the shared cooldown;
## dead special units drop their items.
func _scan_events() -> void:
	for ev: Dictionary in world.events.duplicate():
		match ev["type"]:
			"ability_cast":
				var u: Entity = world._by_id.get(ev["id"])
				var bag := _bag(u)
				if bag != null:
					_on_item_cast(u, bag, ev)
			"died":
				if _unit_bags.has(ev["id"]):
					var bag: Bag = _unit_bags[ev["id"]]
					_unit_bags.erase(ev["id"])
					_drop_on_death(bag, world._by_id.get(ev["id"]))
				_intents.erase(ev["id"])
				_using.erase(ev["id"])


func _on_item_cast(u: Entity, bag: Bag, ev: Dictionary) -> void:
	var slot := -1
	var hint: int = _using.get(u.id, -1)
	var hs := _stack(bag, hint)
	if hs != null and def(hs.item).active == ev["ability"]:
		slot = hint
	else:
		for i in Items.MAX_SLOTS:
			var s: Stack = bag.slots[i]
			if s != null and def(s.item).active == ev["ability"] and (def(s.item).charges <= 0 or s.charges > 0):
				slot = i
				break
	_using.erase(u.id)
	if slot < 0:
		return
	var d := def(bag.slots[slot].item)
	var a: GameData.AbilityDef = world.data.abilities[d.active]
	var before := _maxes(u)
	_start_cooldown(u, bag, d, maxi(d.cooldown_ticks, a.cooldown_at(1)))
	if d.charges > 0:
		_spend(bag, slot)
	world._event("item_used", {"hero": u.id, "player": u.owner, "item": d.id, "slot": slot,
		"charges": _charges_after(bag, slot), "target": ev.get("target", -1), "pos": ev.get("pos", u.position)})
	_after_change(u, bag, before)


func _follow_intents() -> void:
	var ids := _intents.keys()
	ids.sort()
	for id: int in ids:
		var it: Dictionary = _intents[id]
		var u: Entity = world.get_entity(id)
		if u == null:
			_intents.erase(id)
			continue
		if it["kind"] == "pickup":
			var g := ground_item(it["target"])
			if g == null:
				_intents.erase(id)
			elif _near_point(u, g.position):
				_intents.erase(id)
				if receive_error(u, g.item, g.charges).is_empty():
					world._clear_order(u)
					_take_ground(u, g)
				else:
					world._reject_unit(u, receive_error(u, g.item, g.charges))
			elif u.order != Entity.Order.MOVE or u.target_pos != it["pos"]:
				_intents.erase(id)
		else:
			var to: Entity = world.get_entity(it["target"])
			if to == null or _stack(_bag(u), it["slot"]) == null:
				_intents.erase(id)
			elif _near_unit(u, to):
				_intents.erase(id)
				world._clear_order(u)
				var reason := receive_error(to, item_in(u, it["slot"]), charges_in(u, it["slot"]))
				if reason.is_empty():
					_give(u, it["slot"], to)
				else:
					world._reject_unit(u, reason)
			elif u.order != Entity.Order.MOVE or u.target_pos != it["pos"]:
				_intents.erase(id)
			elif to.position != it["pos"]:
				# Follow the moving receiver.
				it["pos"] = to.position
				u.target_pos = to.position


func _run_pending() -> void:
	var kept: Array[Dictionary] = []
	for p in _pending:
		p["ticks"] -= 1
		if p["ticks"] > 0:
			kept.append(p)
			continue
		if p["kind"] == "teleport":
			_teleport(world.get_entity(p["unit"]), p["item"])
		else:
			_reincarnate(p)
	_pending = kept


func _restock() -> void:
	var ids := _shops.keys()
	ids.sort()
	for bid: int in ids:
		var b: Entity = world.get_entity(bid)
		if b == null:
			_shops.erase(bid)
			continue
		var sd := _shop_def(b)
		var st: Array = _shops[bid]
		for i in st.size():
			var e: Dictionary = st[i]
			if int(e["timer"]) <= 0:
				continue
			e["timer"] -= 1
			if e["timer"] > 0:
				continue
			e["count"] += 1
			if e["count"] < int(sd.stock[i]["count"]):
				e["timer"] = sd.stock[i]["restock_ticks"]
			world._event("item_restocked", {"shop": bid, "item": sd.stock[i]["item"], "count": e["count"]})


# --- Effects ---

func _apply_use(u: Entity, bag: Bag, d: Items.ItemDef) -> void:
	for k in ["str", "agi", "int"]:
		if d.use.has(k):
			bag.tome_milli[k] = int(bag.tome_milli.get(k, 0)) + int(d.use[k])
	if d.use.has("xp"):
		world.heroes.add_xp(u, d.use["xp"])
	if d.use.has("levels"):
		var r = world.heroes.record_of(u)
		if r != null:
			var h: GameData.HeroDef = world.heroes.def_of(r)
			var target := mini(h.max_level, r.level + int(d.use["levels"]))
			world.heroes.add_xp(u, maxi(0, h.xp_for_level(target) - r.xp))
	if d.use.has("teleport"):
		_pending.append({"kind": "teleport", "unit": u.id, "ticks": maxi(1, d.use["delay_ticks"]), "item": d.id})


func _teleport(u: Entity, item_id: String) -> void:
	var home := _home(u) if u != null else null
	if home == null:
		return
	var from := u.position
	if u.nav_blocked:
		world.nav.block_circle(u.position, u.radius, -1)
		u.nav_blocked = false
	u.queue.clear()
	world._clear_order(u)
	u.position = world._exit_point(home, u.radius, u.air)
	u.velocity = Vector2i.ZERO
	world._event("item_teleported", {"id": u.id, "player": u.owner, "item": item_id, "from": from, "to": u.position})


func _reincarnate(p: Dictionary) -> void:
	var r = world.heroes.records[p["record"]]
	if not r.dead:
		return
	if r.altar_id >= 0:
		# The charm wins over an altar revive already paid for: refund it.
		world.add_resources(r.player, r.revive_paid)
		r.altar_id = -1
		r.revive_paid = {}
		world._event("hero_revive_cancelled", {"player": r.player, "hero": r.type_id})
	var type: String = world.heroes.form_type(r)
	world.heroes._reviving = r
	var e: Entity = world.spawn_unit(type, r.player, world.free_spot_for(type, p["pos"]))
	world.heroes._reviving = null
	e.hp = maxi(1, world.heroes.max_hp(e) * int(p["pct"]) / 100)
	world._event("hero_revived", {"id": e.id, "player": r.player, "hero": r.type_id, "level": r.level,
		"item": p["item"]})


func _drop_on_death(bag: Bag, victim: Entity) -> void:
	var pos: Vector2i = victim.position if victim != null else Vector2i.ZERO
	var n := 0
	for i in Items.MAX_SLOTS:
		var s: Stack = bag.slots[i]
		if s == null:
			continue
		var d := def(s.item)
		if d.on_death == "keep":
			continue
		bag.slots[i] = null
		if d.on_death == "destroy":
			world._event("item_destroyed", {"hero": victim.id if victim != null else -1, "item": s.item, "slot": i,
				"reason": "death"})
			continue
		_put_ground(s.item, s.charges, pos + _ring(n), "death", victim.id if victim != null else -1)
		n += 1
	bag._bonus = null


# --- Helpers ---

func _bag(e: Entity) -> Bag:
	if e == null or not e.is_unit():
		return null
	var r = world.heroes.record_of(e)
	if r != null:
		return _hero_bags.get(world.heroes.records.find(r))
	return _unit_bags.get(e.id)


## Creates the bag on first use (commands only, never queries).
func _make_bag(e: Entity) -> Bag:
	var bag := _bag(e)
	if bag != null:
		return bag
	bag = Bag.new()
	var r = world.heroes.record_of(e)
	if r != null:
		_hero_bags[world.heroes.records.find(r)] = bag
	else:
		_unit_bags[e.id] = bag
	return bag


func _all_bags() -> Array[Bag]:
	var out: Array[Bag] = []
	for dict: Dictionary in [_hero_bags, _unit_bags]:
		var keys := dict.keys()
		keys.sort()
		for k: int in keys:
			out.append(dict[k])
	return out


func _stack(bag: Bag, slot: int) -> Stack:
	if bag == null or slot < 0 or slot >= Items.MAX_SLOTS:
		return null
	return bag.slots[slot]


func _find(bag: Bag, item_id: String) -> int:
	for i in Items.MAX_SLOTS:
		if bag.slots[i] != null and bag.slots[i].item == item_id:
			return i
	return -1


## Whether `charges` of `d` fit: topping up stacks first, then free slots.
func _room(bag: Bag, cap: int, d: Items.ItemDef, charges: int) -> bool:
	var left := charges
	var free := 0
	for i in cap:
		var s: Stack = bag.slots[i]
		if s == null:
			free += 1
		elif d.stackable and s.item == d.id:
			left -= d.max_stack - s.charges
	if not d.stackable:
		return free > 0
	return left <= 0 or free > 0


## Puts an item in the carrier's bag (stacks first); returns the slot.
func _add(u: Entity, item_id: String, charges: int) -> int:
	var before := _maxes(u)
	var bag := _make_bag(u)
	var d := def(item_id)
	var left := charges
	var slot := -1
	if d.stackable:
		for i in capacity(u):
			var s: Stack = bag.slots[i]
			if s != null and s.item == item_id and s.charges < d.max_stack and left > 0:
				var add := mini(left, d.max_stack - s.charges)
				s.charges += add
				left -= add
				slot = i
	if not d.stackable or left > 0:
		for i in capacity(u):
			if bag.slots[i] == null:
				var s := Stack.new()
				s.uid = _next_uid
				_next_uid += 1
				s.item = item_id
				s.charges = left if d.stackable else charges
				bag.slots[i] = s
				slot = i
				break
	_after_change(u, bag, before)
	return slot


func _remove(u: Entity, bag: Bag, slot: int) -> void:
	var before := _maxes(u)
	bag.slots[slot] = null
	_after_change(u, bag, before)


## Spends one charge; the item is used up at 0 unless it keeps empty.
func _spend(bag: Bag, slot: int) -> void:
	var s: Stack = bag.slots[slot]
	s.charges -= 1
	if s.charges <= 0 and not def(s.item).keep_empty:
		bag.slots[slot] = null
	bag._bonus = null


func _charges_after(bag: Bag, slot: int) -> int:
	var s: Stack = bag.slots[slot]
	return s.charges if s != null else 0


## Max HP and mana (x, y) before a bag change, for _after_change.
func _maxes(u: Entity) -> Vector2i:
	return Vector2i(world.heroes.max_hp(u), world.heroes.max_mana(u))


## After any bag change: the stat cache, granted abilities, and current HP /
## mana following a changed maximum (a gain heals by the same amount, a loss
## only clamps). `before` = _maxes(u) taken before the change.
func _after_change(u: Entity, bag: Bag, before: Vector2i) -> void:
	bag._bonus = null
	var new_hp: int = world.heroes.max_hp(u)
	var new_mana: int = world.heroes.max_mana(u)
	u.hp = clampi(u.hp + maxi(0, new_hp - before.x), 1, new_hp)
	if u.ability_state != null:
		u.ability_state.mana_milli = clampi(u.ability_state.mana_milli + maxi(0, new_mana - before.y) * 1000, 0,
			new_mana * 1000)
	_sync(u, bag)


## Sets the item abilities on the carrier's ability state (rank 1) and takes
## back the ones no longer granted, unless the carrier owns them otherwise.
func _sync(u: Entity, bag: Bag) -> void:
	var want := granted_abilities(u)
	if want.is_empty() and bag.granted.is_empty():
		return
	var s = world.abilities._state(u)
	var r = world.heroes.record_of(u)
	var own: Array[String] = (world.data.units[u.type_id] as GameData.UnitDef).abilities
	for ab in bag.granted:
		if not want.has(ab) and not own.has(ab) and (r == null or not r.learned.has(ab)):
			s.levels.erase(ab)
	for ab in want:
		if int(s.levels.get(ab, 0)) <= 0:
			s.levels[ab] = 1
	bag.granted = want


func _start_cooldown(u: Entity, bag: Bag, d: Items.ItemDef, ticks: int) -> void:
	if ticks <= 0:
		return
	var group := d.group()
	bag.cooldowns[group] = maxi(int(bag.cooldowns.get(group, 0)), ticks)
	if u.ability_state == null:
		return
	# Every item of the group (other potions too) shows and obeys the same wait.
	for s in bag.slots:
		if s != null and def(s.item).group() == group and not def(s.item).active.is_empty():
			var ab := def(s.item).active
			u.ability_state.cooldowns[ab] = maxi(int(u.ability_state.cooldowns.get(ab, 0)), bag.cooldowns[group])


func _cooldown_of(d: Items.ItemDef) -> int:
	var t := d.cooldown_ticks
	if not d.active.is_empty():
		t = maxi(t, (world.data.abilities[d.active] as GameData.AbilityDef).cooldown_at(1))
	return t


func _sum(bag: Bag) -> Bonus:
	var b := Bonus.new()
	for k: String in bag.tome_milli:
		b.attr_milli[k] += bag.tome_milli[k]
	for s in bag.slots:
		if s == null:
			continue
		var d := def(s.item)
		for k: String in d.attr_milli:
			b.attr_milli[k] += d.attr_milli[k]
		b.damage += d.damage
		b.armor += d.armor
		b.hp += d.hp
		b.mana += d.mana
		b.hp_regen_milli += d.hp_regen_milli
		b.mana_regen_milli += d.mana_regen_milli
		b.speed += d.speed
		b.attack_speed_pct += d.attack_speed_pct
		b.vision += d.vision
		b.aura_radius += d.aura_radius
	return b


func _take_ground(u: Entity, g: GroundItem) -> void:
	_ground.erase(g)
	var slot := _add(u, g.item, g.charges)
	world._event("item_picked", {"pickup": g.id, "item": g.item, "hero": u.id, "player": u.owner, "slot": slot,
		"charges": g.charges})


func _put_ground(item_id: String, charges: int, pos: Vector2i, source: String, by: int) -> void:
	var id := spawn_ground(item_id, pos, charges, source)
	# spawn_ground emitted item_dropped; say who dropped it.
	world.events[world.events.size() - 1]["hero"] = by


func _give(u: Entity, slot: int, to: Entity) -> void:
	var bag := _bag(u)
	var s: Stack = bag.slots[slot]
	_remove(u, bag, slot)
	var to_slot := _add(to, s.item, s.charges)
	world._event("item_given", {"from": u.id, "to": to.id, "player": u.owner, "item": s.item, "slot_from": slot,
		"slot_to": to_slot})


func _walk(u: Entity, pos: Vector2i) -> void:
	var q := Entity.QueuedOrder.new()
	q.order = Entity.Order.MOVE
	q.target_pos = pos
	u.queue.clear()
	world._start_order(u, q)


func _near_point(u: Entity, p: Vector2i) -> bool:
	return Fixed.dist(u.position, p) <= u.radius + PICKUP_RANGE


func _near_unit(u: Entity, t: Entity) -> bool:
	return Fixed.dist(u.position, t.position) <= u.radius + t.radius + GIVE_RANGE


## Players share items only with themselves until the sim has teams.
func _allied(a: int, b: int) -> bool:
	return a == b


func _home(u: Entity) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e: Entity in world.entities():
		if e.alive and e.owner == u.owner and e.kind == Entity.Kind.BUILDING and not e.constructing \
				and (world.data.buildings[e.type_id] as GameData.BuildingDef).is_dropoff():
			var d := Fixed.dist(e.position, u.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


func _shop_def(b: Entity) -> Items.ShopDef:
	if b == null or b.kind != Entity.Kind.BUILDING:
		return null
	return (world.data.buildings[b.type_id] as GameData.BuildingDef).shop


func _shop_error(player: int, u: Entity, shop: Entity) -> String:
	var sd := _shop_def(shop)
	if sd == null:
		return "that is not a shop"
	if shop.constructing:
		return "the shop is not finished"
	if shop.owner >= 0 and not _allied(shop.owner, player):
		return "not your shop"
	if Fixed.dist(u.position, shop.position) > shop.radius + u.radius + sd.range:
		return "too far from the shop"
	return ""


## The shop's live shelf, created on its first trade.
func _shelf(shop: Entity, sd: Items.ShopDef) -> Array:
	if not _shops.has(shop.id):
		var st: Array = []
		for e: Dictionary in sd.stock:
			st.append({"count": e["count"], "timer": 0})
		_shops[shop.id] = st
	return _shops[shop.id]


func _price(sd: Items.ShopDef, item_id: String) -> Dictionary:
	var e := sd.entry(item_id)
	if not e.is_empty() and not (e["price"] as Dictionary).is_empty():
		return e["price"]
	return def(item_id).cost


## Sell price: the shop's percent of the item's cost, scaled by the charges
## left (a stack of 3 one-charge potions is worth 3 potions).
func _refund(sd: Items.ShopDef, s: Stack) -> Dictionary:
	var d := def(s.item)
	var out := {}
	for k: String in d.cost:
		var v: int = d.cost[k] * sd.sell_pct
		if d.charges > 0:
			v = v * s.charges / d.charges
		out[k] = v / 100
	return out


func _missing(player: int, requires: Array) -> Array[String]:
	var out: Array[String] = []
	for bid: String in requires:
		if not world._has_finished_building(player, bid):
			out.append(bid)
	return out


static func _ring(k: int) -> Vector2i:
	if k == 0:
		return Vector2i.ZERO
	const DIRS: Array[Vector2i] = [Vector2i(1000, 0), Vector2i(0, 1000), Vector2i(-1000, 0), Vector2i(0, -1000),
		Vector2i(707, 707), Vector2i(-707, 707), Vector2i(-707, -707), Vector2i(707, -707)]
	var ring := 1 + (k - 1) / 8
	return DIRS[(k - 1) % 8] * DROP_SPACING * ring / 1000


func hash_into(h) -> void:
	for dict: Dictionary in [_hero_bags, _unit_bags]:
		var keys := dict.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)
			(dict[k] as Bag).hash_into(h)
	h.add_int(_next_ground_id)
	h.add_int(_next_uid)
	h.add_int(_ground.size())
	for g in _ground:
		g.hash_into(h)
	var ids := _intents.keys()
	ids.sort()
	for id: int in ids:
		var it: Dictionary = _intents[id]
		h.add_int(id)
		h.add_str(it["kind"])
		h.add_int(it["target"])
		h.add_vec(it["pos"])
		h.add_int(int(it.get("slot", -1)))
	ids = _using.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_int(_using[id])
	ids = _shops.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		for e: Dictionary in _shops[id]:
			h.add_int(e["count"])
			h.add_int(e["timer"])
	h.add_int(_pending.size())
	for p in _pending:
		h.add_str(p["kind"])
		h.add_int(p["ticks"])
		h.add_int(int(p.get("unit", p.get("record", -1))))
