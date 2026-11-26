## Idle workers (WC3's idle peasant button): own workers that are doing
## nothing: alive, visible, not inside a building or tunnel, no order and
## nothing queued. Read-only over the World; pure, headless-tested.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")


static func is_idle(world: World, e: Entity, player: int) -> bool:
	if e == null or not e.alive or not e.is_unit() or e.owner != player:
		return false
	if e.hidden or e.mutating or e.in_tunnel:
		return false
	if not (world.data.units[e.type_id] as GameData.UnitDef).has_tag(GameData.TAG_WORKER):
		return false
	return e.order == Entity.Order.IDLE and e.queue.is_empty()


## Idle worker ids, lowest first (a stable cycling order).
static func list(world: World, player: int) -> Array[int]:
	var out: Array[int] = []
	for e in world.entities():
		if is_idle(world, e, player):
			out.append(e.id)
	out.sort()
	return out


## The next idle worker after `last` (wrapping), or -1 if there are none.
static func next_after(ids: Array[int], last: int) -> int:
	if ids.is_empty():
		return -1
	for id in ids:
		if id > last:
			return id
	return ids[0]


## Workers idle now that were busy before (just finished a task); new
## units are not "finished", so ids missing from `busy_before` are skipped.
static func newly_idle(ids: Array[int], busy_before: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		if busy_before.get(id, false):
			out.append(id)
	return out
