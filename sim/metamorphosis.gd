## Pupa stage of a two-step mutation (termite larvae, docs/TERMITES.md):
## a larva mutates into a pupa unit (a normal data/mutations step), the pupa
## sits where it came out, cannot move or attack, and after its data time
## becomes the adult. Killing it kills the adult-to-be; a cancel (the
## CANCEL_MUTATE command on the pupa) turns it back into the larva and
## refunds the pupa's cost. Units opt in with "metamorphosis" in data.
## Events: metamorphosis_progress (once a second), metamorphosis_finished
## {old_id, new_id} (+ "mutated" so selection follows), metamorphosis_cancelled.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")

const PROGRESS_EVENT_TICKS := Fixed.TICK_RATE

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Pupa entity id -> ticks spent in the cocoon so far.
var elapsed: Dictionary = {}
## Whether any unit type in the data is a pupa (skip the scan otherwise).
var _any := false


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)
	for ud: GameData.UnitDef in sim_world.data.units.values():
		if not ud.pupa_into.is_empty():
			_any = true
			break


static func is_pupa(e: Entity) -> bool:
	return e != null and e.is_unit() and e.def != null and not e.def.pupa_into.is_empty()


## 0..100 for the client's progress bar (0 for anything that is not a pupa).
func progress_pct(e: Entity) -> int:
	if not is_pupa(e):
		return 0
	return mini(100, int(elapsed.get(e.id, 0)) * 100 / maxi(1, e.def.pupa_ticks))


func tick() -> void:
	if not _any:
		return
	var w = world
	for e: Entity in w.entities().duplicate():
		if not e.alive or not is_pupa(e):
			continue
		var t: int = int(elapsed.get(e.id, 0)) + 1
		elapsed[e.id] = t
		if t % PROGRESS_EVENT_TICKS == 0:
			w._event("metamorphosis_progress", {"id": e.id, "player": e.owner, "elapsed": t,
				"total": e.def.pupa_ticks})
		if t >= e.def.pupa_ticks:
			var out := _become(e, e.def.pupa_into)
			w._event("metamorphosis_finished", {"old_id": e.id, "new_id": out.id, "player": out.owner,
				"unit": out.type_id})
	# Forget pupae that died or hatched.
	for id: int in elapsed.keys():
		var e: Entity = w.get_entity(id)
		if e == null or not e.alive:
			elapsed.erase(id)


## Cancel on a pupa: back to the larva, cost refunded. Returns false when
## `e` is not a pupa that can be cancelled.
func cancel(e: Entity) -> bool:
	if not is_pupa(e) or e.def.pupa_cancel_to.is_empty() or not e.alive:
		return false
	var refund: Dictionary = e.def.cost.duplicate()
	world.add_resources(e.owner, refund)
	var out := _become(e, e.def.pupa_cancel_to)
	world._event("metamorphosis_cancelled", {"old_id": e.id, "new_id": out.id, "player": out.owner,
		"refund": refund})
	return true


## Swaps `e` for a fresh unit of `type_id` on the same spot, HP ratio and
## evolution record kept (as a mutation does).
func _become(e: Entity, type_id: String) -> Entity:
	var w = world
	var old_max: int = maxi(1, w.max_hp(e))
	var out: Entity = w.spawn_unit(type_id, e.owner, e.position)
	if e.evolution != null:
		w.evolution.attach(out, e.evolution)
	if e.evo_xp != null:
		out.evo_xp = e.evo_xp
	var new_max: int = maxi(1, w.max_hp(out))
	out.hp = clampi(new_max * e.hp / old_max, 1, new_max)
	e.alive = false
	elapsed.erase(e.id)
	w._event("mutated", {"from_id": e.id, "to_id": out.id, "mutation": ""})
	return out


func hash_into(h) -> void:
	var ids: Array = elapsed.keys()
	ids.sort()
	h.add_int(ids.size())
	for id: int in ids:
		h.add_int(id)
		h.add_int(int(elapsed[id]))
