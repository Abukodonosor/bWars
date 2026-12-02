## World layer 7 (extends world_steer.gd): footprint and terrain sliding,
## the per-pair push-out and avoidance of the collision pass, nav blocks.
extends "world_steer.gd"


## Keeps a ground step out of building/resource footprints (except
## `ignore_id`, the one the unit is walking up to): the step is projected
## onto the footprint's surface, so the unit slides along walls. A unit
## already inside (footprint placed on top of it) may only move outward;
## _walk_out takes it the rest of the way.
func _collide_static(u: Entity, from: Vector2i, to: Vector2i, ignore_id: int) -> Vector2i:
	return _collide_static_r(u.radius, u.id, from, to, ignore_id)


func _collide_static_r(r: int, salt: int, from: Vector2i, to: Vector2i, ignore_id: int) -> Vector2i:
	var near: Variant = _static_idx.at(to)
	if near == null:
		return to
	for b: Entity in near:
		if not b.alive or b.id == ignore_id:
			continue
		var push := _push_out(b, to, r, salt)
		if push == Vector2i.ZERO:
			continue
		if _push_out(b, from, r, salt) != Vector2i.ZERO:
			return to if _surface_dist(b, to) >= _surface_dist(b, from) else from
		to += push
	return to


## Ground units do not enter impassable cells: try the full step, then each
## axis alone (sliding along a shore), else stay put. Air never calls this.
func _terrain_step(from: Vector2i, to: Vector2i) -> Vector2i:
	if _passable.is_empty():
		return to
	if to.x >= 0 and to.y >= 0:
		var cx := to.x / _cell
		var cy := to.y / _cell
		if cx < _grid_w and cy < _grid_h and _passable[cy * _grid_w + cx] == 1:
			return to
	var slide_x := Vector2i(to.x, from.y)
	if slide_x != from and ground_passable(slide_x):
		return slide_x
	var slide_y := Vector2i(from.x, to.y)
	if slide_y != from and ground_passable(slide_y):
		return slide_y
	return from


## One pair within the soft margin: avoidance push, and push-out when
## they overlap. (ox, oy) points from j to i.
func _pair(i: int, j: int, ox: int, oy: int, dd: int, reach: int, soft: int) -> void:
	var off := Vector2i(ox, oy)
	var root := Fixed.isqrt(dd)
	var d := root
	if d == 0:
		var a := _cu[i].id
		var b := _cu[j].id
		off = _tiebreak_dir(mini(a, b), maxi(a, b))
		if a > b:
			off = -off
		d = Fixed.TRIG_ONE
	# Soft avoidance for next tick's steering (see _avoid_c).
	var depth := soft - root
	if not (_cown[j] == _cown[i] and _cflag[j] & 2):
		_avoid_c(i, j, off.x, off.y, d, depth, soft)
	if not (_cown[i] == _cown[j] and _cflag[i] & 2):
		_avoid_c(j, i, -off.x, -off.y, d, depth, soft)
	_csleep[i] = 0
	_csleep[j] = 0
	if root >= reach:
		return
	# +1: integer rounding must never leave a sliver of overlap.
	var overlap := reach - root + 1
	if _cown[i] != _cown[j] and RingContact.applies(self, i, j):
		RingContact.resolve(self, i, j, off, d, overlap)
		return
	if _cflag[i] & 1 or _cflag[j] & 1:
		# Someone is walking: soft separation so crowds can compress through
		# chokes. The resolved share grows with depth (a quarter of a light
		# touch, all of it past 75%), and never less than what restores the
		# hard minimum of half the radii sum. Units at rest resolve fully, so
		# idle units settle with no overlap.
		var soft_push := overlap * (reach / 4 + overlap) / reach
		var hard_push := reach / 2 - root + 1
		overlap = clampi(maxi(soft_push, hard_push), 1, overlap)
	var wu := _cw[i]
	var wn := _cw[j]
	var same_owner := _cown[i] == _cown[j] or allied(_cown[i], _cown[j])
	# Enemies shove by raw mass only (no "make way"), and arrived
	# groupmates are bumped, not bulldozed, by the rest of the group.
	if not same_owner or _cag[i] >= 0 and _cag[i] == _cmg[j] or _cag[j] >= 0 and _cag[j] == _cmg[i]:
		wu = _cmass[i]
		wn = _cmass[j]
	if wu == UNPUSHABLE and wn == UNPUSHABLE:
		wu = 1
		wn = 1
	# The heavier unit is displaced less: u moves by wn / (wu + wn). An
	# unpushable side moves exactly zero (no rounding share).
	var mu := overlap * wn / (wu + wn)
	if wn == UNPUSHABLE:
		mu = overlap
	elif wu == UNPUSHABLE:
		mu = 0
	var mn := overlap - mu
	var want_u := Vector2i(off.x * mu / d, off.y * mu / d)
	var want_n := Vector2i(-off.x * mn / d, -off.y * mn / d)
	if same_owner:
		if _cflag[i] & 2 and _cflag[j] & 1:
			want_u += _aside_c(i, j, off, mu)
		elif _cflag[j] & 2 and _cflag[i] & 1:
			want_n += _aside_c(j, i, -off, mn)
	var got_u := _shove_c(i, want_u) if mu > 0 else Vector2i.ZERO
	var got_n := _shove_c(j, want_n) if mn > 0 else Vector2i.ZERO
	# Whoever is blocked (shore, wall) hands the rest to the other.
	if mn > 0 and got_n != want_n and _cmass[i] != UNPUSHABLE:
		_shove_c(i, got_n - want_n)
	elif mu > 0 and got_u != want_u and _cmass[j] != UNPUSHABLE:
		_shove_c(j, got_u - want_u)


## Soft avoidance for packed unit e, away from `other`: in proportion to how
## deep the margin is entered, plus a sidestep when walking into something
## that stands still. Gathered here, steered with next tick.
func _avoid_c(e: int, other: int, offx: int, offy: int, d: int, depth: int, soft: int) -> void:
	var spd := _cspd[e]
	var mag := spd * depth / soft
	var px := offx * mag / d
	var py := offy * mag / d
	var vx := _cvx[e]
	var vy := _cvy[e]
	if (vx != 0 or vy != 0) and not (_cflag[other] & 1) and vx * -offx + vy * -offy > 0:
		var half := spd / 2
		if offx * vy - offy * vx < 0:
			px += -offy * half / d
			py += offx * half / d
		else:
			px += offy * half / d
			py += -offx * half / d
	_csx[e] += px
	_csy[e] += py
	_cflag[e] |= 4


## Extra sideways nudge for an idle unit shoved by a moving one, so it steps
## out of the mover's lane instead of being bulldozed ahead of it.
## `rel` points from the mover to the idle unit.
## (Packed indices; the caller checked idle / moving / same owner.)
func _aside_c(idle: int, mover: int, rel: Vector2i, amount: int) -> Vector2i:
	var v := Vector2i(_cvx[mover], _cvy[mover])
	var vl := _len(v)
	if vl == 0:
		return Vector2i.ZERO
	var perp := Vector2i(-v.y, v.x)
	var side := rel.x * perp.x + rel.y * perp.y
	if side < 0 or side == 0 and (_cu[idle].id & 1) == 1:
		perp = -perp
	return Vector2i(perp.x * amount / vl, perp.y * amount / vl)


## Moves packed unit i by `by` as far as terrain and footprints allow;
## returns how far it actually moved.
func _shove_c(i: int, by: Vector2i) -> Vector2i:
	var from := Vector2i(_cx[i], _cy[i])
	var to := from + by
	var u := _cu[i]
	if not u.air:
		to = _terrain_step(from, _collide_static_r(u.radius, u.id, from, to, -1))
	_cx[i] = to.x
	_cy[i] = to.y
	return to - from


## Pushes a ground unit out of any footprint it overlaps: small overlaps at
## once, deep ones (a building placed on top) at twice its walking speed.
func _walk_out(u: Entity) -> void:
	var near: Variant = _static_idx.at(u.position)
	if near == null:
		return
	for b: Entity in near:
		if not b.alive:
			continue
		var push := _push_out(b, u.position, u.radius, u.id)
		if push == Vector2i.ZERO:
			continue
		var pen := _len(push)
		var step := maxi(u.speed * 2, Fixed.SCALE / 10)
		if pen > u.radius and pen > step:
			push = Vector2i(push.x * step / pen, push.y * step / pen)
		u.position = _terrain_step(u.position, u.position + push)


## Units whose data says blocks_pathing stamp their circle into the nav
## grid while standing idle, and lift it as soon as they move.
func _update_unit_nav_blocks() -> void:
	for u in _entities:
		if not u.blocks_pathing or u.kind != Entity.Kind.UNIT:
			continue
		var want := u.alive and not u.hidden and not u.air and u.order == Entity.Order.IDLE \
			and u.velocity == Vector2i.ZERO
		if want != u.nav_blocked:
			nav.block_circle(u.position, u.radius, 1 if want else -1)
			u.nav_blocked = want
