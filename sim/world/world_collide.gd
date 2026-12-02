## World layer 8 (extends world_push.gd): push weights and the collision
## pass (_resolve_collisions) over every solid unit; most entry points into
## the parts in sim/world/.
extends "world_push.gd"


func _is_moving(u: Entity) -> bool:
	return u.moved_tick == tick and u.velocity != Vector2i.ZERO


func _is_idle(u: Entity) -> bool:
	return u.order == Entity.Order.IDLE and not _is_moving(u) \
		or u.order == Entity.Order.GATHER and u.gather_slot == SLOT_WAITING


## Push weight: data mass times state (idle < moving < busy).
func _push_weight(u: Entity) -> int:
	if not u.pushable:
		return UNPUSHABLE
	if _is_moving(u):
		return u.mass * WEIGHT_MOVING
	if _is_idle(u):
		return u.mass * WEIGHT_IDLE
	return u.mass * WEIGHT_BUSY


## Separates overlapping units and walks ground units out of footprints.
##
## Solid units are packed into arrays and bucketed by (layer, cell) with one
## sort of packed keys; cells are at least one contact distance wide, so
## each unit only meets its own cell and the four "forward" neighbour cells
## (E, SW, S, SE) and every pair is visited exactly once. Positions are
## updated in place (Gauss-Seidel), in sorted order, which is deterministic.
## Units that neither moved nor were pushed since their last check sleep:
## a pair of sleepers is skipped.
func _resolve_collisions() -> void:
	# Everyone asleep (nothing moved or was pushed): nothing can overlap
	# that did not overlap before, so the whole pass is skipped.
	if not _wake_all:
		var any := false
		for u in _entities:
			if u.kind == Entity.Kind.UNIT and u.position != u.last_pos and u.alive:
				any = true
				break
		if not any:
			return
	_cu.clear()
	var n := 0
	var max_r := 0
	var lo_x := 1 << 60
	var lo_y := 1 << 60
	var hi_x := -(1 << 60)
	var hi_y := -(1 << 60)
	_cx.resize(_entities.size())
	_cy.resize(_entities.size())
	_cr.resize(_entities.size())
	_cl.resize(_entities.size())
	_csleep.resize(_entities.size())
	_cown.resize(_entities.size())
	_cspd.resize(_entities.size())
	_cvx.resize(_entities.size())
	_cvy.resize(_entities.size())
	_cflag.resize(_entities.size())
	_csx.resize(_entities.size())
	_csy.resize(_entities.size())
	_cw.resize(_entities.size())
	_cmass.resize(_entities.size())
	_cag.resize(_entities.size())
	_cmg.resize(_entities.size())
	_crange.resize(6)
	_cawake.resize(_entities.size())
	for u in _entities:
		if u.kind != Entity.Kind.UNIT or not u.alive:
			continue
		u.solid = _collides(u)
		u.cur_layer = _layer_of(u)
		var p := u.position
		var asleep := p == u.last_pos and not _wake_all
		if not u.solid:
			if not asleep and not u.air and not u.hidden:
				_walk_out(u)
			if u.position == p:
				u.last_pos = p
			continue
		_cu.append(u)
		_cx[n] = p.x
		_cy[n] = p.y
		_cr[n] = u.radius
		_cl[n] = u.cur_layer
		_csleep[n] = 1 if asleep else 0
		_cawake[n] = 0 if asleep else 1
		_cown[n] = u.owner
		_cspd[n] = u.speed
		_cvx[n] = u.velocity.x
		_cvy[n] = u.velocity.y

		# Inlined _is_moving / _is_idle / _push_weight (runs for every unit).
		var v := u.velocity
		var moving := u.moved_tick == tick and (v.x != 0 or v.y != 0)
		var order := u.order
		var idle := order == Entity.Order.IDLE and not moving \
			or order == Entity.Order.GATHER and u.gather_slot == SLOT_WAITING
		_cflag[n] = (1 if moving else 0) | (2 if idle else 0)
		# Units on hold position hold it (SC2), and so do workers constructing
		# from their slot: nobody pushes them, passers-by go around.
		var planted := order == Entity.Order.HOLD or order == Entity.Order.BUILD and u.build_joined \
			or not moving and (order == Entity.Order.SURROUND or order == Entity.Order.HOLD_RING)
		var mass := u.mass if u.pushable and not planted else UNPUSHABLE
		_cmass[n] = mass
		_cw[n] = UNPUSHABLE if mass == UNPUSHABLE else mass * (WEIGHT_MOVING if moving else (WEIGHT_IDLE if idle else WEIGHT_BUSY))
		_cag[n] = u.arrived_group
		_cmg[n] = u.move_group
		_csx[n] = 0
		_csy[n] = 0
		max_r = maxi(max_r, u.radius)
		lo_x = mini(lo_x, p.x)
		lo_y = mini(lo_y, p.y)
		hi_x = maxi(hi_x, p.x)
		hi_y = maxi(hi_y, p.y)
		n += 1
	_wake_all = false
	_ckeys.resize(n)
	if n == 0:
		return
	_cx0 = _cx.slice(0, n)
	_cy0 = _cy.slice(0, n)
	# Grid over the units' bounding box; cells a full contact distance wide.
	_gc = maxi(2 * max_r + SEP_MARGIN, Fixed.SCALE / 2)
	while (hi_x - lo_x) / _gc * ((hi_y - lo_y) / _gc) > 1 << 20:
		_gc *= 2
	_gx0 = lo_x
	_gy0 = lo_y
	_gw = (hi_x - lo_x) / _gc + 1
	_gh = (hi_y - lo_y) / _gc + 1
	for i in n:
		var cx := (_cx[i] - lo_x) / _gc
		var cy := (_cy[i] - lo_y) / _gc
		_ckeys[i] = (((_cl[i] * _gh + cy) * _gw + cx) << 20) | i
	_ckeys.sort()
	var keys := _ckeys
	var rng := _crange
	var awake := _cawake
	var cur_cell := -1
	for k in n:
		var key := keys[k]
		var i := key & 0xFFFFF
		# Sleepers never look; awake units look at their whole 3x3 block.
		# A pair of awake units is handled by the lower index, a sleeper by
		# the awake unit next to it, so every pair is visited once.
		if awake[i] == 0:
			continue
		var c := key >> 20
		if c != cur_cell:
			# Three rows of the block, each a contiguous key range (found
			# once per cell by binary search on the sorted keys).
			cur_cell = c
			var cx := c % _gw
			var cy := (c / _gw) % _gh
			var left := 1 if cx > 0 else 0
			var right := 2 if cx + 1 < _gw else 1
			for row in 3:
				var y := cy - 1 + row
				if y < 0 or y >= _gh:
					rng[row * 2] = 0
					rng[row * 2 + 1] = 0
				else:
					var mid := c + (row - 1) * _gw
					rng[row * 2] = keys.bsearch((mid - left) << 20)
					rng[row * 2 + 1] = keys.bsearch((mid + right) << 20)
		var ri := _cr[i]
		for q in range(0, 6, 2):
			var t := rng[q]
			var t_end := rng[q + 1]
			while t < t_end:
				var j := keys[t] & 0xFFFFF
				t += 1
				if j == i or awake[j] == 1 and j < i:
					continue
				var reach := ri + _cr[j]
				var soft := reach + SEP_MARGIN
				var ox := _cx[i] - _cx[j]
				if ox >= soft or ox <= -soft:
					continue
				var oy := _cy[i] - _cy[j]
				if oy >= soft or oy <= -soft:
					continue
				var dd := ox * ox + oy * oy
				if dd < soft * soft:
					_pair(i, j, ox, oy, dd, reach, soft)
	# Write back, walk out of footprints, and decide who sleeps next tick.
	for i in n:
		var u := _cu[i]
		u.position = Vector2i(_cx[i], _cy[i])
		if _cflag[i] & 4:
			u.sep_push = Vector2i(_csx[i], _csy[i])
			u.sep_tick = tick
		if not u.air and (_csleep[i] == 0 or u.position.x != _cx0[i] or u.position.y != _cy0[i]):
			_walk_out(u)
		# Only a check that changed nothing lets the unit sleep; if it was
		# pushed it looks again next tick.
		if u.position.x == _cx0[i] and u.position.y == _cy0[i]:
			u.last_pos = u.position

# --- Free spots ---

# --- Harvest slots ---

# --- Group moves ---


# --- Moved to sim/world/ (entry points other code calls; the ones lower
# layers call stay in world_core.gd). One lookup from World, so the per-unit
# tick entries stay cheap. ---

func _apply(cmd: Command) -> void: world_commands._apply(cmd)

func _approach(u: Entity, target: Entity) -> bool: return world_units._approach(u, target)

func _auto_link(e: Entity) -> void: world_tunnels._auto_link(e)

func _build_order_error(u: Entity, building_type: String, pos: Vector2i) -> String: return world_orders._build_order_error(u, building_type, pos)

func _can_build(u: Entity, building_type: String) -> bool: return world_orders._can_build(u, building_type)

func _chase(u: Entity, t: Entity, gap: int) -> void: world_units._chase(u, t, gap)

func _exit_point(b: Entity, r: int = -1, air := false) -> Vector2i: return world_spots._exit_point(b, r, air)

func _give_order(cmd: Command, u: Entity, q: Entity.QueuedOrder) -> void: world_commands._give_order(cmd, u, q)

func _nearest_dropoff(u: Entity) -> Entity: return world_units._nearest_dropoff(u)

func _order_from(cmd: Command, u: Entity) -> Entity.QueuedOrder: return world_commands._order_from(cmd, u)

func _send_along_rally(u: Entity, b: Entity) -> void: world_orders._send_along_rally(u, b)

func _slot_count(node: Entity) -> int: return world_spots._slot_count(node)

func _start_next_queued(u: Entity) -> void: world_orders._start_next_queued(u)

func _start_order(u: Entity, q: Entity.QueuedOrder) -> bool: return world_orders._start_order(u, q)

func _step_unit(u: Entity, goal: Vector2i, ignore_id: int) -> void: world_units._step_unit(u, goal, ignore_id)

func _update_income(b: Entity) -> void: world_units._update_income(b)

func _update_production(b: Entity) -> void: world_units._update_production(b)

func _update_unit(u: Entity) -> void: world_units._update_unit(u)

func free_spot_for(type_id: String, p: Vector2i) -> Vector2i: return world_spots.free_spot_for(type_id, p)

func link_tunnels(a: Entity, b: Entity) -> void: world_tunnels.link_tunnels(a, b)

func target_candidates(u: Entity, r: int, out: Array) -> void: world_units.target_candidates(u, r, out)

func tunnel_in_transit(entrance: Entity) -> int: return world_tunnels.tunnel_in_transit(entrance)

func units_near(p: Vector2i, r: int, out: Array, owner: int = -999) -> void: world_units.units_near(p, r, out, owner)
