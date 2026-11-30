## Editing routes, shared by units (their order queue) and buildings (their
## rally route): the numbered waypoints the HUD draws, and the commands that
## remove one of them (Ctrl+click on its marker). Pure; headless-tested.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const OrderPaths = preload("order_paths.gd")

## Order kinds a unit route can be rebuilt from (others stay put).
const REBUILDABLE := ["move", "attack", "gather"]


## Waypoints after the start, numbered from 1: [{"pos", "kind", "n", ...}].
static func numbered(world: World, e: Entity) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pts := OrderPaths.waypoints(world, e)
	for i in range(1, pts.size()):
		var p: Dictionary = pts[i].duplicate()
		p["n"] = i
		out.append(p)
	return out


## Commands that drop waypoint `n` (1-based) from `e`'s route, or [] if it
## cannot be done (a unit's build / mutate / tunnel step cannot be rebuilt).
static func without(world: World, player: int, e: Entity, n: int) -> Array[Command]:
	var pts := numbered(world, e)
	var out: Array[Command] = []
	if n < 1 or n > pts.size():
		return out
	pts.remove_at(n - 1)
	if e.kind == Entity.Kind.BUILDING:
		var rally_ids: Array[int] = [e.id]
		if pts.is_empty():
			return [Command.clear_rally(world.tick, player, rally_ids)]
		var route: Array[Dictionary] = []
		for p in pts:
			route.append({"pos": p["pos"], "kind": p["kind"], "target_id": int(p.get("target_id", -1))})
		return [Command.set_rally(world.tick, player, rally_ids, route)]
	var ids: Array[int] = [e.id]
	if pts.is_empty():
		return [Command.stop(world.tick, player, ids)]
	for p in pts:
		if not REBUILDABLE.has(p["kind"]):
			return [] as Array[Command]
	for i in pts.size():
		var p: Dictionary = pts[i]
		var shift := i > 0
		var tid: int = int(p.get("target_id", -1))
		match p["kind"]:
			"move":
				out.append(Command.move(world.tick, player, ids, p["pos"], shift))
			"attack":
				if int(p.get("order", -1)) == Entity.Order.ATTACK and tid >= 0:
					out.append(Command.attack(world.tick, player, ids, tid, shift))
				else:
					out.append(Command.attack_move(world.tick, player, ids, p["pos"], shift))
			"gather":
				out.append(Command.gather(world.tick, player, ids, tid, shift))
	return out
