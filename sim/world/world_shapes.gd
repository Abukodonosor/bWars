## World layer 5 (extends world_rules.gd): per-tick indices, collision
## layers and the circle / rectangle shape helpers used by movement.
extends "world_rules.gd"


# --- Unit behaviour ---

# --- Movement ---
#
# Per tick, in entity-id order, every unit that wants to move calls
# _move_toward: it follows its ground path (pathfinder.gd), brakes into the
# goal, turns at its turn rate (slowing while facing away), accelerates
# toward the desired velocity, steers softly away from other moving units,
# and slides along footprints and shores. After all units acted,
# _resolve_collisions pushes every overlapping pair apart, each layer
# (ground, air, burrowed) on its own: the displacement is split by weight
# (data mass x state: idle < moving < busy), so movers shove idle friendlies
# aside while attacking or harvesting units hold their ground; a unit that
# cannot move (terrain, footprint) hands its share to the other. Workers
# walking a gather route pass through other units (SC2 mineral walk) but are
# solid while harvesting at their slot or waiting for one.


func _rebuild_indices() -> void:
	_ensure_static_index()
	var owners := players.size() + 1
	_owner_has.resize(owners)
	_owner_lo.resize(owners)
	_owner_hi.resize(owners)
	_owner_has.fill(false)
	for e in _entities:
		if not e.alive:
			continue
		if e.kind == Entity.Kind.UNIT:
			e.solid = _collides(e)
			e.cur_layer = _layer_of(e)
		if e.kind == Entity.Kind.RESOURCE or e.hidden:
			continue
		var o := e.owner + 1
		if o < 0 or o >= owners:
			continue
		var p := e.position
		if not _owner_has[o]:
			_owner_has[o] = true
			_owner_lo[o] = p
			_owner_hi[o] = p
		else:
			_owner_lo[o] = Vector2i(mini(_owner_lo[o].x, p.x), mini(_owner_lo[o].y, p.y))
			_owner_hi[o] = Vector2i(maxi(_owner_hi[o].x, p.x), maxi(_owner_hi[o].y, p.y))
		_max_target_radius = maxi(_max_target_radius, e.radius)
	_enemy_has.resize(owners)
	_enemy_lo.resize(owners)
	_enemy_hi.resize(owners)
	for o in owners:
		_enemy_has[o] = false
		for q in owners:
			if q == o or not _owner_has[q] or allied(q - 1, o - 1):
				continue
			if not _enemy_has[o]:
				_enemy_has[o] = true
				_enemy_lo[o] = _owner_lo[q]
				_enemy_hi[o] = _owner_hi[q]
			else:
				_enemy_lo[o] = Vector2i(mini(_enemy_lo[o].x, _owner_lo[q].x), mini(_enemy_lo[o].y, _owner_lo[q].y))
				_enemy_hi[o] = Vector2i(maxi(_enemy_hi[o].x, _owner_hi[q].x), maxi(_enemy_hi[o].y, _owner_hi[q].y))


func _ensure_static_index() -> void:
	if not _static_dirty:
		return
	_static_idx.clear()
	for e in _entities:
		# Statics with blocks_pathing false (neutral caches) are walked over,
		# so they are not solid to units either.
		if e.alive and e.kind != Entity.Kind.UNIT and e.blocks_pathing:
			_static_idx.insert_area(e, e.radius + _max_unit_radius + INDEX_PAD)
	_static_dirty = false


## Built on the first target scan of a tick: armies that are only walking
## never pay for it.
func _ensure_target_index() -> void:
	if _target_idx_tick == tick:
		return
	_target_idx_tick = tick
	_target_idx.clear()
	_btarget_idx.clear()
	for e in _entities:
		if e.alive and not e.hidden:
			if e.kind == Entity.Kind.UNIT:
				_target_idx.insert(e, e.owner + 2)
			elif e.kind == Entity.Kind.BUILDING:
				_btarget_idx.insert(e, e.owner + 2)
	_max_building_radius = _btarget_idx.max_radius


func _add_obstacle(e: Entity) -> void:
	if e.blocks_pathing:
		nav.block_shape(e.position, e.radius, e.half_extents, 1)
	_static_dirty = true
	_wake_all = true


## Takes part in unit-unit collision: everything visible, except workers
## walking a gather route (they stand solid while harvesting or waiting).
func _collides(u: Entity) -> bool:
	if u.hidden:
		return false
	if u.order == Entity.Order.GATHER:
		return u.gather_phase == Entity.GatherPhase.HARVEST or u.gather_slot == SLOT_WAITING
	return true


## Collision layer right now: burrowed units leave the ground layer.
static func _layer_of(u: Entity) -> int:
	return CollisionDef.LAYER_BURROWED if u.burrowed else u.layer


# --- Shapes: circles (units, resources) and rectangles (buildings) ---


## Distance from `p` to e's solid shape (0 inside it).
static func _surface_dist(e: Entity, p: Vector2i) -> int:
	if e.half_extents == Vector2i.ZERO:
		return maxi(0, Fixed.dist(p, e.position) - e.radius)
	return _rect_dist(e.position, e.half_extents, p)


## Displacement that moves a circle (p, r) clear of e's shape, or zero.
## Rounded up so the result is really clear. `salt` picks a fixed direction
## when p is exactly on e's centre.
static func _push_out(e: Entity, p: Vector2i, r: int, salt: int) -> Vector2i:
	var c := e.position
	var h := e.half_extents
	if h == Vector2i.ZERO:
		var off := p - c
		var reach := r + e.radius
		var dd := off.x * off.x + off.y * off.y
		if dd >= reach * reach:
			return Vector2i.ZERO
		var d := Fixed.isqrt(dd)
		var k := reach - d
		if d == 0:
			off = _tiebreak_dir(salt, e.id)
			d = Fixed.TRIG_ONE
		return Vector2i((off.x * k + (d - 1) * signi(off.x)) / d, (off.y * k + (d - 1) * signi(off.y)) / d)
	var lx := p.x - c.x
	var ly := p.y - c.y
	var ax := absi(lx)
	var ay := absi(ly)
	if ax >= h.x + r or ay >= h.y + r:
		return Vector2i.ZERO
	var sx := 1 if lx > 0 or lx == 0 and (salt & 1) == 0 else -1
	var sy := 1 if ly > 0 or ly == 0 and (salt & 2) == 0 else -1
	if ax <= h.x and ay <= h.y:
		# Centre inside: out through the nearer side.
		var px := h.x + r - ax
		var py := h.y + r - ay
		return Vector2i(sx * px, 0) if px <= py else Vector2i(0, sy * py)
	if ax <= h.x:
		return Vector2i(0, sy * (h.y + r - ay))
	if ay <= h.y:
		return Vector2i(sx * (h.x + r - ax), 0)
	# Near a corner: away from the corner point.
	var q := Vector2i(c.x + sx * h.x, c.y + sy * h.y)
	var off2 := p - q
	var dd2 := off2.x * off2.x + off2.y * off2.y
	if dd2 >= r * r:
		return Vector2i.ZERO
	var d2 := Fixed.isqrt(dd2)
	var k2 := r - d2
	return Vector2i((off2.x * k2 + (d2 - 1) * signi(off2.x)) / d2, (off2.y * k2 + (d2 - 1) * signi(off2.y)) / d2)


## The point `gap` outside e's shape nearest to `p` (where a unit of radius
## gap stands to touch it).
static func _approach_point(e: Entity, p: Vector2i, gap: int) -> Vector2i:
	var c := e.position
	var h := e.half_extents
	if h == Vector2i.ZERO:
		var off := p - c
		var d := Fixed.isqrt(off.x * off.x + off.y * off.y)
		if d == 0:
			off = Vector2i(0, 1)
			d = 1
		var r := e.radius + gap
		return c + Vector2i(off.x * r / d, off.y * r / d)
	var q := Vector2i(clampi(p.x, c.x - h.x, c.x + h.x), clampi(p.y, c.y - h.y, c.y + h.y))
	if q != p:
		var o := p - q
		var od := Fixed.isqrt(o.x * o.x + o.y * o.y)
		return q + Vector2i(o.x * gap / od, o.y * gap / od)
	var lx := p.x - c.x
	var ly := p.y - c.y
	if h.x - absi(lx) <= h.y - absi(ly):
		return Vector2i(c.x + (1 if lx >= 0 else -1) * (h.x + gap), p.y)
	return Vector2i(p.x, c.y + (1 if ly >= 0 else -1) * (h.y + gap))


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return Fixed.dist(a, b)


static func _len(v: Vector2i) -> int:
	return Fixed.isqrt(v.x * v.x + v.y * v.y)


func _face(u: Entity, at: Vector2i) -> void:
	var to := at - u.position
	if to != Vector2i.ZERO:
		_turn_toward(u, Fixed.atan2i(to.y, to.x))


## Turns at most turn_rate toward `heading`; returns the error left.
func _turn_toward(u: Entity, heading: int) -> int:
	var diff := Fixed.angle_diff(u.facing, heading)
	if absi(diff) <= u.turn_rate:
		u.facing = heading
		return 0
	u.facing = Fixed.wrap_angle(u.facing + (u.turn_rate if diff > 0 else -u.turn_rate))
	return absi(diff) - u.turn_rate


## A fixed, id-derived direction for exactly stacked units (scale TRIG_ONE).
static func _tiebreak_dir(a: int, b: int) -> Vector2i:
	var ang := (a * 1237 + b * 2903) & (Fixed.ANGLE_FULL - 1)
	return Vector2i(Fixed.cos_of(ang), Fixed.sin_of(ang))
