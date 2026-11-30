## World layer 6 (extends world_shapes.gd): one tick of steering toward a
## goal (_move_toward) and path following (_waypoint).
extends "world_shapes.gd"


## One tick of steering toward `goal`, stopping `stop_dist` short of it.
## With `foot` (a building or resource), the goal is its shape: the unit
## walks to the nearest point of it and stops with its edge `stop_dist` from
## it. Returns MOVING, ARRIVED, or BLOCKED (no progress for STALL_GIVE_UP
## ticks, or a dead-end short of an unreachable goal).
func _move_toward(u: Entity, goal: Vector2i, stop_dist: int = 0, foot: Entity = null) -> int:
	u.moved_tick = tick
	var pos := u.position
	var max_s := u.speed
	if u.speed_cap > 0 and u.speed_cap < max_s:
		max_s = u.speed_cap
	if max_s <= 0 or u.encircled and encircle.pinned(u):
		u.velocity = Vector2i.ZERO
		return BLOCKED
	# A new goal (not a chased target drifting) restarts progress tracking.
	if _d2(goal, u.path_goal) > REPLAN_DRIFT * REPLAN_DRIFT:
		u.stall_ticks = 0
		u.best_dist = 0
	var aim := goal
	_wp_final = true
	_wp_short = false
	if u.air:
		u.path_goal = goal
	else:
		aim = _waypoint(u, goal, foot)
		if _wp_short:
			u.velocity = Vector2i.ZERO
			return BLOCKED
	if foot != null:
		if _wp_final:
			# Stand just touching (2 units inside, walked out next pass).
			aim = _approach_point(foot, pos, u.radius + stop_dist - 2)
		stop_dist = 0
	var to := aim - pos
	var d := Fixed.isqrt(to.x * to.x + to.y * to.y)
	# Distance left to the goal; only exact on the final leg (where it is
	# used), elsewhere "at least d" is enough.
	var goal_d := d if _wp_final else d + stop_dist + 1
	if goal_d <= stop_dist:
		u.velocity = Vector2i.ZERO
		return ARRIVED
	# Progress bookkeeping: stalls trigger re-planning, crowd arrival, give
	# up. Progress is getting closer to the current waypoint; reaching one
	# resets it (see _waypoint), so detours on a path count as progress.
	if u.best_dist == 0:
		u.best_dist = d
	elif d < u.best_dist - maxi(1, max_s / 8):
		u.best_dist = d
		u.stall_ticks = 0
	else:
		u.stall_ticks += 1
		if u.stall_ticks == STALL_REPLAN:
			u.path_version = -1
		if u.stall_ticks == STALL_GIVE_UP:
			_path_failed(u, "no progress for %d s" % (STALL_GIVE_UP / TICK_RATE), goal)
		if u.stall_ticks >= STALL_GIVE_UP:
			return BLOCKED
	if u.move_group >= 0 and _arrived_groups.has(u.move_group) \
			and (u.stall_ticks >= STALL_ARRIVE and u.stall_ticks % 8 == 0 \
			or _wp_final and goal_d <= _crowd_radius(u)) and _touches_arrived_groupmate(u):
		u.velocity = Vector2i.ZERO
		return ARRIVED
	# Desired speed: brake on the final leg unless a queued move follows.
	var want := max_s
	if _wp_final and not _continues_moving(u):
		want = mini(want, Fixed.isqrt(2 * u.accel * (goal_d - stop_dist)))
	var err := 0
	if d > 0:
		# Already facing the way (within ~0.5 degrees): skip the atan2.
		var fc := Fixed.cos_of(u.facing)
		var fs := Fixed.sin_of(u.facing)
		var dot := fc * to.x + fs * to.y
		var cr := fc * to.y - fs * to.x
		if dot <= 0 or absi(cr) * 128 > dot:
			err = _turn_toward(u, Fixed.atan2i(to.y, to.x))
	# Slow down while facing away, but keep creeping (a quarter of speed) so
	# a unit can step back the very tick after an attack (stutter step).
	want = maxi(want * Fixed.cos_of(err) / Fixed.TRIG_ONE, want / 4) if err < Fixed.ANGLE_QUARTER else want / 4
	var vd := Vector2i.ZERO
	if d > 0:
		vd = Vector2i(to.x * want / d, to.y * want / d)
	if u.sep_tick == tick - 1:
		vd += u.sep_push
	var esc := to
	if u.stall_ticks >= STALL_ARRIVE and d > 0 and u.encircle_mask != 0 and not u.air:
		# Stuck against an enemy ring: head for the nearest open sector, or
		# stop trying when there is none (no sliding along the ring).
		esc = encircle.escape_dir(u, to)
		if esc == Vector2i.ZERO:
			u.velocity = Vector2i.ZERO
			return BLOCKED
		if esc != to:
			vd = Vector2i(esc.x * max_s / d, esc.y * max_s / d)
	if u.stall_ticks >= STALL_ARRIVE and d > 0 and esc == to:
		# Stuck behind something: mostly sideways (full speed across, a
		# quarter ahead), switching sides every 8 ticks, to get around it.
		var side := 1 if ((u.id + u.stall_ticks / 8) & 1) == 0 else -1
		vd = Vector2i(to.x * (max_s / 4) / d, to.y * (max_s / 4) / d) \
			+ Vector2i(-to.y * side * max_s / d, to.x * side * max_s / d)
	var dv := vd - u.velocity
	var acc := u.accel
	if dv.x * dv.x + dv.y * dv.y > acc * acc:
		var dvl := _len(dv)
		dv = Vector2i(dv.x * acc / dvl, dv.y * acc / dvl)
	var v := u.velocity + dv
	var v2 := v.x * v.x + v.y * v.y
	if v2 > max_s * max_s:
		var vl := _len(v)
		v = Vector2i(v.x * max_s / vl, v.y * max_s / vl)
		v2 = v.x * v.x + v.y * v.y
	u.velocity = v
	var next := pos + v
	var status := MOVING
	var rest := goal_d - stop_dist
	if _wp_final and v2 > 0 and rest * rest <= v2:
		# Land exactly: on the point, or just inside stop_dist (attack range).
		if stop_dist == 0:
			next = aim
		else:
			var m := mini(d, goal_d - stop_dist + 2)
			next = pos + Vector2i(to.x * m / d, to.y * m / d)
		status = ARRIVED
	if not u.air:
		next = move_step.advance(u, pos, next, foot.id if foot != null else -1)
	u.position = next
	if status == ARRIVED and stop_dist == 0 and next != aim:
		status = MOVING
	if status == ARRIVED and not _continues_moving(u):
		u.velocity = Vector2i.ZERO
	return status


## Next point to steer at, maintaining u.path. Sets _wp_final when steering
## at the goal itself, _wp_short when the path dead-ends before an
## unreachable goal (MOVE gives up there; approaches keep pushing at it).
func _waypoint(u: Entity, goal: Vector2i, foot: Entity) -> Vector2i:
	var need_plan := u.path_version < 0
	if not need_plan and u.path_goal != goal:
		var drift := _dist(u.path_goal, goal)
		if foot == null and u.path_complete and drift <= REPLAN_DRIFT and not u.path.is_empty():
			u.path[u.path.size() - 1] = goal
			u.path_goal = goal
		else:
			need_plan = true
	if not need_plan and u.path_version != nav.version:
		if nav.path_still_clear(u.path_version, u.position, u.path, u.path_index):
			u.path_version = nav.version
		else:
			need_plan = true
	if need_plan:
		var plan_goal := goal
		if foot != null:
			# Plan to just outside the footprint's near side, not into it.
			plan_goal = _approach_point(foot, u.position, u.radius + nav.cell)
		var res: Variant = nav.plan(u.position, plan_goal)
		if res == null:
			# Over this tick's planning budget: head straight for now.
			_wp_final = true
			return goal
		u.path = res["points"]
		u.path_index = 0
		u.best_dist = 0
		u.path_goal = goal
		u.path_version = nav.version
		u.path_complete = res["complete"] and foot == null
	var n := u.path.size()
	if n == 0 or u.path_index >= n:
		# No reachable point at all, or past the end: the last stretch to a
		# footprint goes straight at it (path_index == n marks that leg).
		_wp_final = true
		_wp_short = foot == null and n == 0
		return goal
	var at := u.path_index
	var p := u.position
	while u.path_index < n - 1:
		var w: Vector2i = u.path[u.path_index]
		var wx := w.x - p.x
		var wy := w.y - p.y
		if wx * wx + wy * wy > WAYPOINT_REACH * WAYPOINT_REACH:
			break
		u.path_index += 1
	# Cheap periodic shortcut when pushed off the line or the path bends.
	if u.path_index < n - 1 and (tick + u.id) % 32 == 0 and nav.has_budget() \
			and nav.los(u.position, u.path[u.path_index + 1]):
		u.path_index += 1
	if u.path_index != at:
		u.best_dist = 0
		u.stall_ticks = 0
	if u.path_index < n - 1:
		_wp_final = false
		return u.path[u.path_index]
	if u.path_complete:
		_wp_final = true
		return goal
	# Last point of a path that ends short of the goal.
	var last := u.path[n - 1]
	if foot != null and _d2(u.position, last) <= WAYPOINT_REACH * WAYPOINT_REACH:
		u.path_index = n
		u.best_dist = 0
		_wp_final = true
		return goal
	if foot == null and _d2(u.position, last) <= WAYPOINT_REACH * WAYPOINT_REACH / 4:
		# The planner stops short of goals inside a footprint's clearance
		# band (a builder's slot, a spot hugging a wall). If the unit fits
		# at the goal and it is close, finish the stretch straight.
		if _d2(last, goal) <= 4 * nav.cell * nav.cell and _point_open(goal, u.radius):
			u.path_index = n
			u.best_dist = 0
			_wp_final = true
			return goal
		_wp_short = true
		return last
	_wp_final = foot == null
	return last


static func _d2(a: Vector2i, b: Vector2i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy


## Whether a shift-queued move follows, so the unit runs through the
## waypoint instead of braking into it.
func _continues_moving(u: Entity) -> bool:
	if u.queue.is_empty():
		return false
	var nx: int = u.queue[0].order
	return nx == Entity.Order.MOVE or nx == Entity.Order.ATTACK_MOVE


## How far from its goal a unit of a group may stop when it bumps into an
## arrived groupmate: about the radius of the packed group.
func _crowd_radius(u: Entity) -> int:
	return (u.radius * 2 + FORMATION_GAP) * (Fixed.isqrt(u.group_size) + 1)


## Looks in the last collision pass's grid (cells cover a full contact
## distance, so the 3x3 block around the unit is enough).
func _touches_arrived_groupmate(u: Entity) -> bool:
	if _ckeys.is_empty():
		return false
	var p := u.position
	var cx := _fdiv(p.x - _gx0, _gc)
	var cy := _fdiv(p.y - _gy0, _gc)
	var layer := u.cur_layer
	for y in range(cy - 1, cy + 2):
		if y < 0 or y >= _gh:
			continue
		for x in range(cx - 1, cx + 2):
			if x < 0 or x >= _gw:
				continue
			var c := (layer * _gh + y) * _gw + x
			var k := _ckeys.bsearch(c << 20)
			var end := _ckeys.bsearch((c + 1) << 20)
			while k < end:
				var n: Entity = _cu[_ckeys[k] & 0xFFFFF]
				k += 1
				if n == u or not n.alive or n.arrived_group != u.move_group or n.order != Entity.Order.IDLE:
					continue
				var reach := u.radius + n.radius + SEP_MARGIN
				if _d2(p, n.position) <= reach * reach:
					return true
	return false


static func _fdiv(a: int, b: int) -> int:
	return a / b if a >= 0 else -((-a + b - 1) / b)
