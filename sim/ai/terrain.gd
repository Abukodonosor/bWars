## Terrain sense: the defensive rally point at the narrowest walkable spot
## (a choke, e.g. a bridge) on the way from the bot's base toward the enemy,
## pulled back onto the highest nearby ground when a height lookup is given.
## Computed once (it reads only the static terrain grid).
extends RefCounted

const Fixed = preload("../fixed.gd")

## Search range along the base -> enemy line (world units).
const NEAR := 10
const FAR := 34
const STEP := 2
## Widest gap that still counts as a choke (world units).
const MAX_SCAN := 14

var _bot_ref: WeakRef
var bot:
	get:
		return _bot_ref.get_ref()
## Where the army waits and defends from.
var rally := Vector2i.ZERO
## The choke itself and its width in world units (0 = none found).
var choke := Vector2i.ZERO
var choke_width := 0


func _init(b) -> void:
	_bot_ref = weakref(b)
	compute(b.world, b.start, b.enemy_start, b.height_at)


func compute(world, from: Vector2i, to: Vector2i, height_at: Callable) -> void:
	var dist := Fixed.dist(from, to)
	rally = from + _dir(from, to, mini(12 * Fixed.SCALE, dist / 3))
	if dist <= 0:
		return
	var best_score := 1 << 40
	for d in range(NEAR, FAR + 1, STEP):
		var dd := d * Fixed.SCALE
		if dd >= dist / 2:
			break
		var p := from + _dir(from, to, dd)
		if not world.ground_passable(p):
			continue
		var w := width_at(world, p, _dir(from, to, Fixed.SCALE))
		# Narrow wins; a little closer to home breaks ties.
		var score := w * 10 + d
		if w < MAX_SCAN * 2 and score < best_score:
			best_score = score
			choke = p
			choke_width = w
	if choke_width > 0:
		# Stand just behind the choke, on the best ground nearby.
		var back := choke - _dir(from, to, 3 * Fixed.SCALE)
		rally = back
		if height_at.is_valid():
			var best_h := -1e9
			for k in range(1, 6):
				var c := choke - _dir(from, to, k * Fixed.SCALE)
				if not world.ground_passable(c):
					continue
				var h: float = height_at.call(Vector2(Fixed.to_float(c.x), Fixed.to_float(c.y)))
				if h > best_h + 0.25:
					best_h = h
					rally = c


## Walkable width across `forward` at p (world units, both sides).
static func width_at(world, p: Vector2i, forward: Vector2i) -> int:
	var side := Vector2i(-forward.y, forward.x)
	var w := 0
	for sgn: int in [1, -1]:
		for k in range(1, MAX_SCAN * 2 + 1):
			var q := p + side * sgn * k / 2
			if not world.ground_passable(q):
				break
			w += 1
	return w / 2


static func _dir(a: Vector2i, b: Vector2i, length: int) -> Vector2i:
	var d := Fixed.dist(a, b)
	if d <= 0:
		return Vector2i.ZERO
	return Vector2i((b.x - a.x) * length / d, (b.y - a.y) * length / d)
