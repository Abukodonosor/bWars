## Cancelling and demolishing with race costs (docs/CANCEL.md, cancel_rules.gd):
##   cancel_build       an unfinished site (construction refund; builders may
##                      die by race), a base regrowing in place (upgrade
##                      refund), or a running demolition (stops it)
##   cancel_upgrade     research in progress or a regrowing base (upgrade refund)
##   cancel_queue_slot  one production queue slot (queue refund)
##   demolish           a finished building: the demolish refund is paid
##                      out over the demolition time, then it is removed
## Refunds go straight to the bank; supply held by a queued unit is free at
## once (supply_used counts the queue). The worker-loss roll uses the World
## rng stream, so it is deterministic.
## Events: construction_cancelled, upgrade_cancelled, research_cancelled,
## production_cancelled, demolish_started, demolish_cancelled, demolished.
extends RefCounted

const Entity = preload("entity.gd")
const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const StateHash = preload("state_hash.gd")
const CancelRules = preload("cancel_rules.gd")
const PlacementRules = preload("placement_rules.gd")

var _world_ref: WeakRef
## building id -> {"left", "total", "refund": {res: amount}, "paid": {res: amount}}
var demolishing: Dictionary = {}


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


func _own_building(player: int, b: Entity) -> bool:
	return b != null and b.alive and b.kind == Entity.Kind.BUILDING and b.owner == player


func cancel_build(player: int, b: Entity) -> String:
	if _own_building(player, b) and demolishing.has(b.id):
		demolishing.erase(b.id)
		_world_ref.get_ref()._event("demolish_cancelled", {"id": b.id, "building": b.type_id, "player": player})
		return ""
	if not _own_building(player, b) or not b.constructing:
		return "not your unfinished building"
	if b.upgrade_hp > 0:
		return _cancel_regrowth(player, b)
	var w = _world_ref.get_ref()
	var def: GameData.BuildingDef = w.data.buildings[b.type_id]
	var refund := CancelRules.refund(def.cost, CancelRules.refund_pct(w.data, def, "construction"))
	var crew: Array[int] = []
	for wid: int in b.build_slots:
		if wid >= 0:
			crew.append(wid)
	w.add_resources(player, refund)
	w.construction._dismiss_crew(b)
	b.alive = false
	var lost := _roll_worker_loss(def, b, crew)
	w._event("construction_cancelled", {"id": b.id, "building": b.type_id, "player": player, "refund": refund,
		"workers_lost": lost})
	return ""


## Builders lost by race (cancel_rules construction.worker_loss), only for a
## site more than WORKER_LOSS_MIN_PROGRESS_PCT built. One roll per builder,
## in slot order.
func _roll_worker_loss(def: GameData.BuildingDef, b: Entity, crew: Array[int]) -> Array[int]:
	var w = _world_ref.get_ref()
	var lost: Array[int] = []
	var chance := CancelRules.worker_loss_milli(w.data, def)
	if chance <= 0 or b.build_total <= 0 \
			or b.build_progress * 100 <= b.build_total * CancelRules.WORKER_LOSS_MIN_PROGRESS_PCT:
		return lost
	for wid in crew:
		var u: Entity = w.get_entity(wid)
		if u != null and u.alive and w.rng.range_int(0, 999) < chance:
			lost.append(wid)
			w._kill(u, -1)
	return lost


func cancel_upgrade(player: int, b: Entity) -> String:
	if not _own_building(player, b):
		return "not your building"
	var w = _world_ref.get_ref()
	if w.research_sys.active.has(b.id):
		var r: Dictionary = w.research_sys.active[b.id]
		var lv: int = w.research_sys.level_of(player, str(r["id"]))
		var levels: Array = w.research_sys._levels(str(r["id"]))
		var cost: Dictionary = levels[lv].get("cost", {}) if lv < levels.size() else {}
		var refund := CancelRules.refund(cost, CancelRules.refund_pct(w.data, w.data.buildings[b.type_id], "upgrade"))
		w.research_sys.active.erase(b.id)
		w.add_resources(player, refund)
		w._event("research_cancelled", {"id": b.id, "player": player, "upgrade": r["id"], "refund": refund})
		return ""
	if b.constructing and b.upgrade_hp > 0:
		return _cancel_regrowth(player, b)
	return "nothing to cancel"


## A base regrowing to its next level goes back to the level it grew from.
func _cancel_regrowth(player: int, b: Entity) -> String:
	var w = _world_ref.get_ref()
	var def: GameData.BuildingDef = w.data.buildings[b.type_id]
	var refund := CancelRules.refund(def.cost, CancelRules.refund_pct(w.data, def, "upgrade"))
	w.add_resources(player, refund)
	w.construction._dismiss_crew(b)
	var to: String = def.upgrades_from
	PlacementRules.revert_upgrade(w, b)
	w._event("upgrade_cancelled", {"id": b.id, "building": def.id, "to": to, "player": player, "refund": refund})
	# The client and the bot listen for this one for any unfinished building.
	w._event("construction_cancelled", {"id": b.id, "building": def.id, "player": player, "refund": refund,
		"workers_lost": [] as Array[int]})
	return ""


func cancel_queue_slot(player: int, b: Entity, slot: int) -> String:
	if not _own_building(player, b):
		return "not your building"
	if slot < 0 or slot >= b.production.size():
		return "no such queue slot"
	var w = _world_ref.get_ref()
	var unit: String = b.production[slot]
	var ud: GameData.UnitDef = w.data.units[unit]
	var refund := CancelRules.refund(ud.cost, CancelRules.refund_pct(w.data, w.data.buildings[b.type_id], "queue"))
	b.production.remove_at(slot)
	if slot == 0:
		b.production_timer = 0
	w.add_resources(player, refund)
	w._event("production_cancelled", {"id": b.id, "player": player, "unit": unit, "slot": slot, "refund": refund})
	return ""


func demolish(player: int, b: Entity) -> String:
	if not _own_building(player, b):
		return "not your building"
	var w = _world_ref.get_ref()
	if b.constructing:
		return "cancel the construction instead"
	if demolishing.has(b.id):
		return "already being demolished"
	if not b.production.is_empty() or w.research_sys.active.has(b.id):
		return "empty its queue first"
	var def: GameData.BuildingDef = w.data.buildings[b.type_id]
	var ticks := CancelRules.demolish_ticks(w.data, def)
	demolishing[b.id] = {"left": ticks, "total": ticks, "paid": {},
		"refund": CancelRules.refund(def.cost, CancelRules.refund_pct(w.data, def, "demolish"))}
	w._event("demolish_started", {"id": b.id, "building": b.type_id, "player": player, "seconds": ticks / Fixed.TICK_RATE})
	return ""


func is_demolishing(b: Entity) -> bool:
	return b != null and demolishing.has(b.id)


## Pays each demolition's refund pro rata (exact by the end) and removes
## buildings whose time is up.
func tick() -> void:
	if demolishing.is_empty():
		return
	var w = _world_ref.get_ref()
	var ids := demolishing.keys()
	ids.sort()
	for bid: int in ids:
		var d: Dictionary = demolishing[bid]
		var b: Entity = w.get_entity(bid)
		if b == null or not b.alive:
			demolishing.erase(bid)
			continue
		d["left"] = int(d["left"]) - 1
		var done: int = int(d["total"]) - int(d["left"])
		var pay := {}
		for k: String in d["refund"]:
			var due: int = int(d["refund"][k]) * done / int(d["total"])
			var step: int = due - int(d["paid"].get(k, 0))
			if step > 0:
				pay[k] = step
				d["paid"][k] = due
		if not pay.is_empty():
			w.add_resources(b.owner, pay)
		if int(d["left"]) <= 0:
			demolishing.erase(bid)
			b.alive = false
			w._event("demolished", {"id": bid, "building": b.type_id, "player": b.owner, "refund": d["paid"].duplicate()})


func hash_into(h: StateHash) -> void:
	var ids := demolishing.keys()
	ids.sort()
	for bid: int in ids:
		var d: Dictionary = demolishing[bid]
		h.add_int(bid)
		h.add_int(int(d["left"]))
		var ks: Array = (d["paid"] as Dictionary).keys()
		ks.sort()
		for k: String in ks:
			h.add_str(k)
			h.add_int(int(d["paid"][k]))
