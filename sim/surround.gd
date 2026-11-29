## Surround and Hold Ring orders (docs/SURROUND.md). The units of one owner
## ordered onto the same target share a ring: melee at contact, ranged on a
## wider ring behind at their attack range. Slots are evenly spaced; members
## are sorted by their current bearing from the target and the ring is
## rotated to the circular mean of (bearing - slot), so each unit walks the
## least (deterministic: ties by id). Recomputed every tick from the current
## state (no stored assignment), so the ring re-forms as members die and
## follows the target. At its slot a unit stands planted (friends cannot shove
## it, enemies never can) and fights the target when in range.
## Hold Ring: the same, for the rules' hold_ring_seconds, then the unit stops.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")

const SLOT_REACH := Fixed.SCALE / 5
const CONTACT_GAP := Fixed.SCALE / 20
const RANGED_INSET := Fixed.SCALE / 4

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Derived per tick: unit id -> slot point.
var _slot := {}
var _slot_tick := -1


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


static func is_ring_order(order: int) -> bool:
	return order == Entity.Order.SURROUND or order == Entity.Order.HOLD_RING


func order_error(player: int, u: Entity, t: Entity) -> String:
	var w = world
	if t == null or not t.is_unit():
		return "surround needs an enemy unit"
	if not w.is_hostile(player, t.owner):
		return "cannot surround a friendly unit"
	if u.air or not w.can_attack(u, t):
		return "cannot surround that"
	if not w.vision.can_see(player, t):
		return "target is not visible"
	return ""


func start(u: Entity, q) -> bool:
	var t: Entity = world.get_entity(q.target_id)
	if not order_error(u.owner, u, t).is_empty():
		return false
	u.order = q.order
	u.attack_target = t.id
	u.timer = world.encircle.hold_ring_ticks if q.order == Entity.Order.HOLD_RING else 0
	return true


func update(u: Entity) -> void:
	var w = world
	var t: Entity = w.get_entity(u.attack_target)
	if t == null or not w.can_attack(u, t) or not w.vision.can_see(u.owner, t):
		w._clear_order(u)
		return
	if u.order == Entity.Order.HOLD_RING:
		u.timer -= 1
		if u.timer <= 0:
			w._clear_order(u)
			return
	var slot := slot_of(u)
	var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
	var at_slot := Fixed.dist(u.position, slot) <= SLOT_REACH
	if not at_slot:
		var status: int = w._move_toward(u, slot)
		at_slot = status != w.MOVING or u.stall_ticks >= w.STALL_ARRIVE
	if at_slot:
		u.velocity = Vector2i.ZERO
		w._face(u, t.position)
		if w.combat.gap(u, t) <= ud.attack_range:
			w._fight(u, t)


## The unit's current slot (u must be on a ring order).
func slot_of(u: Entity) -> Vector2i:
	var w = world
	if _slot_tick != w.tick:
		_rebuild()
	return _slot.get(u.id, u.position)


func _rebuild() -> void:
	var w = world
	_slot_tick = w.tick
	_slot.clear()
	var groups := {}
	var keys: Array = []
	for e: Entity in w._entities:
		if not e.alive or e.kind != Entity.Kind.UNIT or not is_ring_order(e.order):
			continue
		var k := Vector2i(e.attack_target, e.owner)
		if not groups.has(k):
			groups[k] = []
			keys.append(k)
		groups[k].append(e)
	for k: Vector2i in keys:
		var t: Entity = w.get_entity(k.x)
		if t != null:
			_place(t, groups[k])


func _place(t: Entity, members: Array) -> void:
	var w = world
	var melee: Array = []
	var ranged: Array = []
	var melee_r := 0
	for u: Entity in members:
		var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
		if ud != null and ud.is_ranged():
			ranged.append(u)
		else:
			melee.append(u)
			melee_r = maxi(melee_r, t.radius + 2 * u.radius + CONTACT_GAP)
	_ring(t, melee, func(u: Entity) -> int: return t.radius + u.radius + CONTACT_GAP)
	_ring(t, ranged, func(u: Entity) -> int:
		var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
		var r: int = t.radius + u.radius + maxi(0, ud.attack_range - RANGED_INSET)
		return maxi(r, melee_r + u.radius) if not melee.is_empty() else r)


## Even slots for one ring; `radius_of(u)` is the unit's distance from the target.
func _ring(t: Entity, ring: Array, radius_of: Callable) -> void:
	var n := ring.size()
	if n == 0:
		return
	var order := assign(t.position, ring)
	for i in n:
		var u: Entity = order[i][0]
		var a: int = order[i][1]
		var r: int = radius_of.call(u)
		_slot[u.id] = t.position + Vector2i(Fixed.cos_of(a) * r / Fixed.TRIG_ONE, Fixed.sin_of(a) * r / Fixed.TRIG_ONE)


## Shared ring assignment (the bot and tests use it too): [[unit, slot angle]]
## sorted by bearing, slots evenly spaced and rotated to minimise movement.
static func assign(center: Vector2i, units: Array) -> Array:
	var n := units.size()
	var rows: Array = []
	for u: Entity in units:
		var off: Vector2i = u.position - center
		rows.append([u, Fixed.atan2i(off.y, off.x) if off != Vector2i.ZERO else (u.id * 811) & (Fixed.ANGLE_FULL - 1)])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[1] < b[1] or a[1] == b[1] and (a[0] as Entity).id < (b[0] as Entity).id)
	var step := Fixed.ANGLE_FULL / maxi(1, n)
	var sx := 0
	var sy := 0
	for i in n:
		var d: int = rows[i][1] - i * step
		sx += Fixed.cos_of(d)
		sy += Fixed.sin_of(d)
	var offset: int = Fixed.atan2i(sy, sx) if sx != 0 or sy != 0 else rows[0][1]
	var out: Array = []
	for i in n:
		out.append([rows[i][0], (offset + i * step) & (Fixed.ANGLE_FULL - 1)])
	return out
