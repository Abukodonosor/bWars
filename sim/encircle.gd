## Encircled / isolated status for ground units (docs/SURROUND.md).
## Every interval_ticks (staggered by id) each ground unit with an enemy body
## within reach gets a sector mask: sector k is blocked when the unit, moving
## that way, would hit an enemy body grown by half its own radius (a big
## body covers more sectors, one body never more than half) or a wall, water, a cliff, a
## footprint or the map edge. No enemy body near: nothing is blocked, walls
## alone never encircle.
## - encircled: blocked share >= threshold_percent + encircle_resist (heroes
##   and bosses default to hero_resist_percent). An encircled unit does not
##   walk (world._move_toward), cannot enter tunnels unless it is a tunnel
##   unit, but attacks and casts; carry lifts it out (carried units are
##   hidden, so they are freed).
## - isolated (only tracked while encircled): no friendly unit within
##   isolation_radius. Encircled and isolated takes isolated_damage_percent
##   more damage (combat.gd _damage).
## - Air, burrowed, hidden and tunnelling units are never encircled.
## Entity fields: encircled, encircle_pct, encircle_mask, isolated.
## Events: unit_encircled {id, pct, isolated}, unit_freed {id}.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const CollisionDef = preload("collision_def.gd")

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()

var sectors := 12
var threshold_pct := 75
var hero_resist := 15
var reach := Fixed.SCALE / 2
var isolation_radius := 6 * Fixed.SCALE
var isolated_bonus_pct := 15
var interval := 5
var bot_escape_pct := 50
var bot_min_melee := 4
var hold_ring_ticks := 12 * Fixed.TICK_RATE
var _near: Array = []


func _init(sim_world, cfg: Dictionary) -> void:
	_world_ref = weakref(sim_world)
	sectors = clampi(int(cfg.get("sectors", sectors)), 4, 32)
	threshold_pct = clampi(int(cfg.get("threshold_percent", threshold_pct)), 1, 100)
	hero_resist = clampi(int(cfg.get("hero_resist_percent", hero_resist)), 0, 100)
	reach = Fixed.from_float(float(cfg.get("reach", 0.5)))
	isolation_radius = Fixed.from_float(float(cfg.get("isolation_radius", 6.0)))
	isolated_bonus_pct = clampi(int(cfg.get("isolated_damage_percent", isolated_bonus_pct)), 0, 100)
	interval = maxi(1, int(cfg.get("interval_ticks", interval)))
	bot_escape_pct = clampi(int(cfg.get("bot_escape_percent", bot_escape_pct)), 1, 100)
	bot_min_melee = maxi(1, int(cfg.get("bot_min_melee", bot_min_melee)))
	hold_ring_ticks = maxi(1, Fixed.seconds_to_ticks(float(cfg.get("hold_ring_seconds", 12.0))))


## After collisions: re-evaluate the units whose turn it is.
func tick() -> void:
	var w = world
	for e: Entity in w._entities:
		if e.kind == Entity.Kind.UNIT and e.alive and (w.tick + e.id) % interval == 0:
			_evaluate(e)


func can_be_encircled(u: Entity) -> bool:
	return u.alive and not u.air and not u.burrowed and not u.hidden and not u.in_tunnel \
		and u.cur_layer == CollisionDef.LAYER_GROUND


func threshold_of(u: Entity) -> int:
	var ud: GameData.UnitDef = world.data.units.get(u.type_id)
	var resist := 0
	if ud != null:
		if ud.encircle_resist >= 0:
			resist = ud.encircle_resist
		elif ud.has_tag(GameData.TAG_HERO) or ud.has_tag("boss"):
			resist = hero_resist
	return mini(100, threshold_pct + resist)


func _evaluate(u: Entity) -> void:
	var mask := 0
	if can_be_encircled(u):
		mask = body_mask(u)
		if mask != 0:
			mask |= _terrain_mask(u, mask)
	u.encircle_mask = mask
	u.encircle_pct = _bits(mask) * 100 / sectors
	# One sector of hysteresis: a ring re-forming at the threshold does not flicker.
	var need := threshold_of(u) - (100 / sectors if u.encircled else 0)
	var now := mask != 0 and u.encircle_pct >= need
	u.isolated = now and not _friend_near(u)
	if now == u.encircled:
		return
	u.encircled = now
	if now:
		world._event("unit_encircled", {"id": u.id, "pct": u.encircle_pct, "isolated": u.isolated})
	else:
		world._event("unit_freed", {"id": u.id})


## Sectors blocked by enemy ground bodies within reach.
func body_mask(u: Entity) -> int:
	var w = world
	_near.clear()
	w.units_near(u.position, u.radius + reach + Fixed.SCALE, _near)
	var mask := 0
	for n: Entity in _near:
		if n == u or not n.alive or n.hidden or n.air or n.burrowed or not n.solid \
				or not w.is_hostile(u.owner, n.owner):
			continue
		var off: Vector2i = n.position - u.position
		var dd := off.x * off.x + off.y * off.y
		# The body grown by half the unit's radius: a gap wider than that
		# radius stays open (docs/SURROUND.md).
		var r := n.radius + u.radius / 2
		var d := Fixed.isqrt(dd)
		if d - u.radius - n.radius > reach:
			continue
		var half := Fixed.ANGLE_QUARTER
		if d > r:
			half = Fixed.atan2i(r, Fixed.isqrt(dd - r * r))
		mask |= _arc(Fixed.atan2i(off.y, off.x), half)
	return mask


func _arc(bearing: int, half: int) -> int:
	var m := 0
	for k in sectors:
		if absi(Fixed.angle_diff(bearing, center_angle(k))) <= half:
			m |= 1 << k
	return m


func _terrain_mask(u: Entity, skip: int) -> int:
	var w = world
	var m := 0
	var probe := u.radius + reach
	for k in sectors:
		if skip & (1 << k):
			continue
		var a := center_angle(k)
		var q: Vector2i = u.position + Vector2i(Fixed.cos_of(a) * probe / Fixed.TRIG_ONE, Fixed.sin_of(a) * probe / Fixed.TRIG_ONE)
		if not w.map_bounds.has_point(q) or not w._point_open(q, 1):
			m |= 1 << k
	return m


func center_angle(k: int) -> int:
	return (k * Fixed.ANGLE_FULL + Fixed.ANGLE_FULL / 2) / sectors


func sector_of(dir: Vector2i) -> int:
	var a := Fixed.atan2i(dir.y, dir.x)
	return (a * sectors / Fixed.ANGLE_FULL) % sectors


func _bits(m: int) -> int:
	var c := 0
	while m != 0:
		m &= m - 1
		c += 1
	return c


func _friend_near(u: Entity) -> bool:
	var w = world
	_near.clear()
	w.units_near(u.position, isolation_radius, _near)
	for n: Entity in _near:
		if n != u and n.alive and not n.hidden and w.allied(u.owner, n.owner) \
				and Fixed.dist(u.position, n.position) <= isolation_radius + n.radius:
			return true
	return false


## The unit cannot walk this tick.
func pinned(u: Entity) -> bool:
	return u.encircled and not u.air and not u.hidden


## Percent of damage taken (100 normally).
func taken_pct(t: Entity) -> int:
	return 100 + isolated_bonus_pct if t.encircled and t.isolated else 100


## A stalled walker whose way `to` is blocked by the ring: the nearest open
## sector's direction (length of `to`), `to` itself when that way is open
## (other steering applies), or ZERO when every sector is blocked.
func escape_dir(u: Entity, to: Vector2i) -> Vector2i:
	var m := u.encircle_mask
	var s := sector_of(to)
	if m & (1 << s) == 0:
		return to
	var l := Fixed.isqrt(to.x * to.x + to.y * to.y)
	for step in range(1, sectors / 2 + 1):
		for k in [s + step, s - step]:
			var kk: int = (k + sectors) % sectors
			if m & (1 << kk) == 0:
				var a := center_angle(kk)
				return Vector2i(Fixed.cos_of(a) * l / Fixed.TRIG_ONE, Fixed.sin_of(a) * l / Fixed.TRIG_ONE)
	return Vector2i.ZERO


## Tunnel units (tag "tunneler" or "burrow") may still use tunnels.
func tunnel_error(u: Entity) -> String:
	if not u.encircled:
		return ""
	var ud: GameData.UnitDef = world.data.units.get(u.type_id)
	if ud != null and (ud.has_tag("tunneler") or ud.has_tag(GameData.TAG_BURROW)):
		return ""
	return "unit is encircled"


func hash_into(h) -> void:
	for e: Entity in world._entities:
		if e.encircle_mask != 0 or e.encircled:
			h.add_int(e.id)
			h.add_int(e.encircle_mask)
			h.add_int((1 if e.encircled else 0) | (2 if e.isolated else 0))
