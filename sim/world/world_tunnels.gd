## World tunnels: entrances, links, travelling through and collapse.
extends RefCounted

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")

var wo: World


func _init(world: World) -> void:
	wo = world


func _is_entrance(e: Entity) -> bool:
	return e.kind == Entity.Kind.BUILDING and (wo.data.buildings[e.type_id] as GameData.BuildingDef).is_tunnel()


## Links two finished own entrances. Each entrance has at most one partner;
## linking drops any previous partner's link. tunnel_id is the lower id.
func link_tunnels(a: Entity, b: Entity) -> void:
	for e: Entity in [a, b]:
		var old := wo.get_entity(e.linked_to)
		if old != null:
			old.linked_to = -1
			old.tunnel_id = -1
	a.linked_to = b.id
	b.linked_to = a.id
	a.tunnel_id = mini(a.id, b.id)
	b.tunnel_id = a.tunnel_id
	wo._event("tunnel_linked", {"a": a.id, "b": b.id})


func _apply_link(cmd: Command) -> void:
	var a := wo.get_entity(cmd.target_id)
	var b := wo.get_entity(cmd.unit_ids[0]) if not cmd.unit_ids.is_empty() else null
	if a == null or b == null or a == b or a.owner != cmd.player or b.owner != cmd.player 			or not _is_entrance(a) or not _is_entrance(b):
		wo._reject(cmd, "pick two of your tunnel entrances")
	elif a.constructing or b.constructing:
		wo._reject(cmd, "entrance is not finished")
	else:
		link_tunnels(a, b)


## A newly dug entrance links itself to the player's oldest unlinked finished
## entrance, so digging two holes makes a working tunnel without extra clicks.
func _auto_link(e: Entity) -> void:
	for other in wo._entities:
		if other != e and other.alive and other.owner == e.owner and _is_entrance(other) 				and not other.constructing and other.linked_to < 0:
			link_tunnels(other, e)
			return


func _collapse(e: Entity) -> void:
	e.alive = false
	var partner := wo.get_entity(e.linked_to)
	if partner != null:
		partner.linked_to = -1
		partner.tunnel_id = -1
	wo._event("tunnel_collapsed", {"id": e.id})


func _tunnel_error(u: Entity, e: Entity) -> String:
	if u.air:
		return "flying units cannot use tunnels"
	if u.encircled and not wo.encircle.tunnel_error(u).is_empty():
		return wo.encircle.tunnel_error(u)
	# Neutral (map) entrances are open to every player's ground units.
	if e == null or (e.owner != u.owner and e.owner >= 0) or not _is_entrance(e):
		return "not your tunnel entrance"
	if e.constructing:
		return "entrance is not finished"
	if wo.get_entity(e.linked_to) == null:
		return "entrance is not linked"
	return ""


## Units currently underground on the link that `entrance` belongs to.
func tunnel_in_transit(entrance: Entity) -> int:
	var n := 0
	for e in wo._entities:
		if e.alive and e.in_tunnel and (e.tunnel_from == entrance.id or e.tunnel_from == entrance.linked_to):
			n += 1
	return n


## Walk to the entrance, wait in its FIFO line if the link is at capacity,
## travel hidden for travel_time, and come out at the linked exit. If the
## exit collapsed meanwhile the unit comes back out where it went in.
func _update_tunnel(u: Entity) -> void:
	if u.in_tunnel:
		u.timer -= 1
		if u.timer > 0:
			return
		var exit := wo.get_entity(u.target_id)
		var back := wo.get_entity(u.tunnel_from)
		var out: Entity = exit if exit != null else back
		u.in_tunnel = false
		u.hidden = false
		if out != null:
			u.position = wo.world_spots._exit_point(out, u.radius, u.air)
		wo._event("tunnel_exited", {"id": u.id, "at": out.id if out != null else -1})
		u.tunnel_from = -1
		wo.world_orders._clear_order(u)
		return
	var entrance := wo.get_entity(u.target_id)
	var reason := _tunnel_error(u, entrance)
	if not reason.is_empty():
		wo._reject_unit(u, reason)
		_leave_line(u)
		wo.world_orders._clear_order(u)
		return
	if not wo.world_units._approach(u, entrance):
		return
	if not entrance.tunnel_waiting.has(u.id):
		entrance.tunnel_waiting.append(u.id)
	var bd: GameData.BuildingDef = wo.data.buildings[entrance.type_id]
	var full := bd.tunnel_capacity > 0 and tunnel_in_transit(entrance) >= bd.tunnel_capacity
	if full or entrance.tunnel_waiting[0] != u.id:
		return
	entrance.tunnel_waiting.pop_front()
	u.queue.clear()
	u.in_tunnel = true
	u.hidden = true
	u.tunnel_from = entrance.id
	u.target_id = entrance.linked_to
	u.timer = bd.tunnel_travel_ticks
	u.position = entrance.position
	wo._event("tunnel_entered", {"id": u.id, "entrance": entrance.id})


func _leave_line(u: Entity) -> void:
	for e in wo._entities:
		if e.alive and e.kind == Entity.Kind.BUILDING:
			e.tunnel_waiting.erase(u.id)
