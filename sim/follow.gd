## Follow order (docs/FOLLOW.md): Command.follow(tick, player, ids, target, shift).
##
## Followers of one target (per owner) share slots on a ring around it at
## follow distance (sum of radii + FOLLOW_GAP), assigned like Surround
## (sim/surround.gd assign: least walking, deterministic) and recomputed each
## tick, so the escort re-paths as the target moves.
##   friendly target  escort: stay on the slot, never attack it
##   hostile target   chase: attack when in range (melee closes in, ranged
##                    keeps its range); followers that cannot attack it keep
##                    follow distance
## Ends on the target's death ("target_died"), or when it is out of sight: the
## follower walks to the last known position and stops ("lost_vision"). Any
## other order replaces it ("replaced"). Shift-queued like any order.
## Data flag follow_match_speed (unit): near its slot the follower moves no
## faster than the target, so an escort does not surge and stop.
## Events: follow_started {unit, target, hostile}, follow_ended {unit, target, reason}.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const GameData = preload("game_data.gd")
const StateHash = preload("state_hash.gd")
const Surround = preload("surround.gd")
const MoveStep = preload("move_step.gd")

## World units between the two bodies (on top of the sum of radii).
const FOLLOW_GAP := Fixed.SCALE * 3 / 2
const SLOT_REACH := Fixed.SCALE / 4
## follow_match_speed applies within this many follow distances of the slot.
const MATCH_ZONE := 2

var _world_ref: WeakRef
## unit id -> target id, for every unit on a follow order.
var following: Dictionary = {}
var _slot := {}
var _slot_tick := -1


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


func order_error(player: int, u: Entity, t: Entity) -> String:
	var w = _world_ref.get_ref()
	if t == null or not t.alive or not t.is_unit():
		return "follow needs a unit"
	if t == u:
		return "cannot follow itself"
	if u.speed <= 0:
		return "this unit cannot move"
	if not w.vision.can_see(player, t):
		return "target is not visible"
	return ""


func start(u: Entity, q) -> bool:
	var w = _world_ref.get_ref()
	var t: Entity = w.get_entity(q.target_id)
	if not order_error(u.owner, u, t).is_empty():
		return false
	if following.has(u.id) and int(following[u.id]) != t.id:
		w._event("follow_ended", {"unit": u.id, "target": following[u.id], "reason": "replaced"})
	u.order = Entity.Order.FOLLOW
	u.target_id = t.id
	u.target_pos = t.position
	following[u.id] = t.id
	w._event("follow_started", {"unit": u.id, "target": t.id, "hostile": w.is_hostile(u.owner, t.owner)})
	return true


func update(u: Entity) -> void:
	var w = _world_ref.get_ref()
	var t: Entity = w.get_entity(u.target_id)
	if t == null or not t.alive:
		_end(u, "target_died")
		return
	if not w.vision.can_see(u.owner, t):
		# Lost: go to where it was last seen, then stop.
		if w._move_toward(u, u.target_pos) != w.MOVING:
			_end(u, "lost_vision")
		return
	u.target_pos = t.position
	if w.is_hostile(u.owner, t.owner) and w.can_attack(u, t):
		var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
		if w.combat.gap(u, t) <= ud.attack_range:
			u.velocity = Vector2i.ZERO
			w._fight(u, t)
		else:
			w._chase(u, t, ud.attack_range)
		return
	var slot := slot_of(u)
	if Fixed.dist(u.position, slot) <= MoveStep.reach(u, SLOT_REACH):
		u.velocity = Vector2i.ZERO
		w._face(u, t.position + t.velocity * 8)
		return
	if t.velocity != Vector2i.ZERO:
		# A slot that moves away is not a stall: progress tracking (re-plan,
		# give up) only applies while the target stands still.
		u.stall_ticks = 0
		u.best_dist = 0
	var cap := u.speed_cap
	var ud2: GameData.UnitDef = w.data.units.get(u.type_id)
	if ud2 != null and ud2.follow_match_speed and t.speed > 0 \
			and Fixed.dist(u.position, slot) <= MATCH_ZONE * follow_distance(u, t):
		u.speed_cap = t.speed
	w._move_toward(u, slot)
	u.speed_cap = cap


static func follow_distance(u: Entity, t: Entity) -> int:
	return u.radius + t.radius + FOLLOW_GAP


func _end(u: Entity, reason: String) -> void:
	var w = _world_ref.get_ref()
	var target: int = following.get(u.id, u.target_id)
	following.erase(u.id)
	w._clear_order(u)
	w._event("follow_ended", {"unit": u.id, "target": target, "reason": reason})


## Once per tick: units whose follow order was replaced (or that died).
func tick() -> void:
	if following.is_empty():
		return
	var w = _world_ref.get_ref()
	var ids := following.keys()
	ids.sort()
	for uid: int in ids:
		var u: Entity = w.get_entity(uid)
		if u == null or not u.alive or u.order != Entity.Order.FOLLOW:
			var target: int = following[uid]
			following.erase(uid)
			w._event("follow_ended", {"unit": uid, "target": target, "reason": "replaced" if u != null and u.alive else "died"})


func slot_of(u: Entity) -> Vector2i:
	var w = _world_ref.get_ref()
	if _slot_tick != w.tick:
		_rebuild()
	return _slot.get(u.id, u.position)


func _rebuild() -> void:
	var w = _world_ref.get_ref()
	_slot_tick = w.tick
	_slot.clear()
	var groups := {}
	var keys: Array = []
	var ids := following.keys()
	ids.sort()
	for uid: int in ids:
		var u: Entity = w.get_entity(uid)
		if u == null or not u.alive or u.order != Entity.Order.FOLLOW:
			continue
		var k := Vector2i(u.target_id, u.owner)
		if not groups.has(k):
			groups[k] = []
			keys.append(k)
		groups[k].append(u)
	for k: Vector2i in keys:
		var t: Entity = w.get_entity(k.x)
		if t == null:
			continue
		for row: Array in Surround.assign(t.position, groups[k]):
			var u: Entity = row[0]
			var r := follow_distance(u, t)
			_slot[u.id] = t.position + Vector2i(Fixed.cos_of(row[1]) * r / Fixed.TRIG_ONE, Fixed.sin_of(row[1]) * r / Fixed.TRIG_ONE)


func hash_into(h: StateHash) -> void:
	var ids := following.keys()
	ids.sort()
	for uid: int in ids:
		h.add_int(uid)
		h.add_int(int(following[uid]))
