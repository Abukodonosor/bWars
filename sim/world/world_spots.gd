## World free spots, harvest slots and group-move formations.
extends RefCounted

const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const CollisionDef = preload("res://sim/collision_def.gd")

var wo: World


func _init(world: World) -> void:
	wo = world


## Nearest spot around `b` where a unit of radius `r` stands clear of other
## units (same layer), footprints and water: rings outward from the
## building's edge, starting at its front (+y, seeded spread so batches fan
## out) and alternating sides.
func _exit_point(b: Entity, r: int = -1, air := false) -> Vector2i:
	if r < 0:
		r = wo._max_unit_radius
	var spread := Fixed.ANGLE_FULL / 16
	var base := Fixed.ANGLE_QUARTER + wo.rng.range_int(-spread, spread)
	var step_out := 2 * r + World.EXIT_GAP
	var reach := b.radius + r + World.EXIT_RINGS * step_out + wo._max_unit_radius
	var layer := CollisionDef.LAYER_AIR if air else CollisionDef.LAYER_GROUND
	var near: Array = []
	for e in wo._entities:
		if e.alive and e.kind == Entity.Kind.UNIT and wo._collides(e) and wo._layer_of(e) == layer \
				and absi(e.position.x - b.position.x) <= reach and absi(e.position.y - b.position.y) <= reach:
			near.append(e)
	wo._ensure_static_index()
	for ring in World.EXIT_RINGS:
		var out := r + World.EXIT_GAP + ring * step_out
		var around := b.radius + out
		var count := maxi(8, around * 6283 / 1000 / step_out)
		for k in count:
			var idx := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
			var ang := base + idx * Fixed.ANGLE_FULL / count
			var c := Fixed.cos_of(ang)
			var s := Fixed.sin_of(ang)
			# Distance from the centre to the footprint edge along (c, s).
			var edge := b.radius
			if b.half_extents != Vector2i.ZERO:
				var tx := b.half_extents.x * Fixed.TRIG_ONE / absi(c) if c != 0 else 1 << 40
				var ty := b.half_extents.y * Fixed.TRIG_ONE / absi(s) if s != 0 else 1 << 40
				edge = mini(tx, ty)
			var p := b.position + Vector2i(c * (edge + out) / Fixed.TRIG_ONE, s * (edge + out) / Fixed.TRIG_ONE)
			if _spot_free(p, r, air, near):
				return p
	return b.position + Vector2i(0, b.radius + r + World.EXIT_GAP)


## Nearest spot to `p` where a new `type_id` unit stands clear of units of
## its layer, footprints and water: `p` itself, else rings around it.
## Eggs and summons use this so they never hatch on top of each other.
func free_spot_for(type_id: String, p: Vector2i) -> Vector2i:
	var ud: GameData.UnitDef = wo.data.units.get(type_id)
	if ud == null:
		return p
	var r := ud.radius
	var step_out := 2 * r + World.EXIT_GAP
	var reach := (World.EXIT_RINGS + 1) * step_out + wo._max_unit_radius
	var layer := CollisionDef.LAYER_AIR if ud.air else CollisionDef.LAYER_GROUND
	var near: Array = []
	for e in wo._entities:
		if e.alive and e.kind == Entity.Kind.UNIT and wo._collides(e) and wo._layer_of(e) == layer \
				and absi(e.position.x - p.x) <= reach and absi(e.position.y - p.y) <= reach:
			near.append(e)
	wo._ensure_static_index()
	if _spot_free(p, r, ud.air, near):
		return p
	for ring in range(1, World.EXIT_RINGS * 2 + 1):
		var dist := ring * step_out
		var count := maxi(6, dist * 6283 / 1000 / step_out)
		for k in count:
			var ang := k * Fixed.ANGLE_FULL / count + ring * 97
			var q := p + Vector2i(Fixed.cos_of(ang) * dist / Fixed.TRIG_ONE, Fixed.sin_of(ang) * dist / Fixed.TRIG_ONE)
			if _spot_free(q, r, ud.air, near):
				return q
	return p


## Dry ground with room for a circle of radius r clear of every footprint.
func _point_open(p: Vector2i, r: int) -> bool:
	if not wo.ground_passable(p):
		return false
	wo._ensure_static_index()
	var statics: Variant = wo._static_idx.at(p)
	if statics != null:
		for s: Entity in statics:
			if s.alive and wo._push_out(s, p, r, 0) != Vector2i.ZERO:
				return false
	return true


func _spot_free(p: Vector2i, r: int, air: bool, near: Array) -> bool:
	if not air:
		if not wo.ground_passable(p):
			return false
		var statics: Variant = wo._static_idx.at(p)
		if statics != null:
			for s: Entity in statics:
				if s.alive and wo._push_out(s, p, r, 0) != Vector2i.ZERO:
					return false
	for n: Entity in near:
		var reach := r + n.radius
		if wo._d2(p, n.position) < reach * reach:
			return false
	return true


func _slot_count(node: Entity) -> int:
	var around := node.radius + wo._max_gatherer_radius
	return maxi(1, around * 6283 / 1000 / (2 * wo._max_gatherer_radius + World.SLOT_GAP))


func _slot_point(u: Entity, node: Entity, slot: int) -> Vector2i:
	var ang := slot * Fixed.ANGLE_FULL / _slot_count(node)
	var r := node.radius + u.radius
	return node.position + Vector2i(Fixed.cos_of(ang) * r / Fixed.TRIG_ONE, Fixed.sin_of(ang) * r / Fixed.TRIG_ONE)


## Free harvest slot nearest to the worker (lowest index on ties), or -1.
func _claim_slot(u: Entity, node: Entity) -> int:
	var best := -1
	var best_d := 0
	for s in _slot_count(node):
		var holder := wo.get_entity(wo._slot_owner.get(node.id * 256 + s, -1))
		if holder != null and holder != u and holder.order == Entity.Order.GATHER \
				and holder.target_id == node.id and holder.gather_slot == s:
			continue
		var p := _slot_point(u, node, s)
		if not u.air and not _slot_open(u, node, p):
			continue
		var d := wo._d2(u.position, p)
		if best < 0 or d < best_d:
			best = s
			best_d = d
	return best


## Walks a gathering worker to its slot: straight in when the slot is close
## in angle, else along the outer ring in eighth-turn hops (never through
## the node).
func _step_to_slot(u: Entity, node: Entity, sp: Vector2i) -> void:
	var rel := u.position - node.position
	var cur := Fixed.atan2i(rel.y, rel.x)
	var want := Fixed.atan2i(sp.y - node.position.y, sp.x - node.position.x)
	var diff := Fixed.angle_diff(cur, want)
	var aim := sp
	if absi(diff) > Fixed.ANGLE_FULL / 8:
		var ang := cur + (Fixed.ANGLE_FULL / 8 if diff > 0 else -Fixed.ANGLE_FULL / 8)
		var r := node.radius + 3 * u.radius + World.SLOT_GAP
		aim = node.position + Vector2i(Fixed.cos_of(ang) * r / Fixed.TRIG_ONE, Fixed.sin_of(ang) * r / Fixed.TRIG_ONE)
	var next := Fixed.step_toward(u.position, aim, maxi(u.speed, 1))
	u.velocity = next - u.position
	u.moved_tick = wo.tick
	if u.velocity != Vector2i.ZERO:
		wo._turn_toward(u, Fixed.atan2i(u.velocity.y, u.velocity.x))
	u.position = next if u.air else wo._terrain_step(u.position, next)


## A slot is usable when a worker standing there is on dry ground and clear
## of every footprint except the node itself.
func _slot_open(u: Entity, node: Entity, p: Vector2i) -> bool:
	if not wo.ground_passable(p):
		return false
	wo._ensure_static_index()
	var statics: Variant = wo._static_idx.at(p)
	if statics != null:
		for s: Entity in statics:
			if s != node and s.alive and wo._push_out(s, p, u.radius, 0) != Vector2i.ZERO:
				return false
	return true


## Turns one MOVE / ATTACK_MOVE command into per-unit goals, SC2 style: if
## the target is outside the group's bounding box the group keeps its shape,
## squeezed to a compact blob; if it is inside, everyone converges on the
## point. Shift-queued commands use each unit's previous waypoint as its
## place in the shape, so queued formations stay intact.
func _plan_formation(cmd: Command, orders: Array) -> void:
	var n := orders.size()
	var slowest := 0
	var max_r := 0
	for pair: Array in orders:
		var u: Entity = pair[0]
		var q: Entity.QueuedOrder = pair[1]
		q.group = cmd.seq
		q.group_size = n
		if slowest == 0 or u.speed < slowest:
			slowest = u.speed
		max_r = maxi(max_r, u.radius)
	if n < 2:
		return
	if cmd.keep_pace and slowest > 0:
		for pair: Array in orders:
			(pair[1] as Entity.QueuedOrder).speed_cap = slowest
	var anchors: Array[Vector2i] = []
	var sum := Vector2i.ZERO
	# Vector2i is 32-bit: start the box from int32 extremes, not 1 << 60.
	var lo := Vector2i(2147483647, 2147483647)
	var hi := Vector2i(-2147483648, -2147483648)
	for pair: Array in orders:
		var a := _plan_anchor(pair[0], cmd.queued)
		anchors.append(a)
		sum += a
		lo = Vector2i(mini(lo.x, a.x), mini(lo.y, a.y))
		hi = Vector2i(maxi(hi.x, a.x), maxi(hi.y, a.y))
	var t := wo.clamp_to_map(cmd.target_pos)
	if t.x >= lo.x - World.FORMATION_BOX_PAD and t.x <= hi.x + World.FORMATION_BOX_PAD \
			and t.y >= lo.y - World.FORMATION_BOX_PAD and t.y <= hi.y + World.FORMATION_BOX_PAD:
		return
	var c := Vector2i(sum.x / n, sum.y / n)
	var far := 0
	for a in anchors:
		far = maxi(far, wo._dist(a, c))
	# Radius of n discs packed with a small gap (~ spacing * sqrt(n) / 2).
	var spacing := max_r * 2 + World.FORMATION_GAP
	var allowed := spacing * (Fixed.isqrt(n * 4 / 3) + 1) / 2
	for i in n:
		var off := anchors[i] - c
		if far > allowed:
			off = Vector2i(off.x * allowed / far, off.y * allowed / far)
		(orders[i][1] as Entity.QueuedOrder).target_pos = wo.clamp_to_map(t + off)


## Where a unit will be when a new order for it starts.
func _plan_anchor(u: Entity, queued: bool) -> Vector2i:
	if not queued:
		return u.position
	for i in range(u.queue.size() - 1, -1, -1):
		var q := u.queue[i]
		if q.order == Entity.Order.MOVE or q.order == Entity.Order.ATTACK_MOVE:
			return q.target_pos
		if q.target_id >= 0:
			var t := wo.get_entity(q.target_id)
			return t.position if t != null else u.position
	if u.order == Entity.Order.MOVE or u.order == Entity.Order.ATTACK_MOVE:
		return u.target_pos
	return u.position
