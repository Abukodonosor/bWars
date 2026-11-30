## Stable movement at high speed (speed pass, docs/BALANCE_NOTES.md).
##
## World._move_toward computes one velocity per tick. Footprint and terrain
## checks only look at where a step ends, so a step longer than a thin
## obstacle could jump over it. Here a ground step longer than the cap (3/4 of
## the smallest unit collision radius in the data) is split into equal
## sub-steps, each checked against footprints and terrain; a sub-step that is
## stopped or deflected ends the move for this tick. Steps under the cap (most
## units) take the original one-check path, so they behave exactly as before.
##
## reach() widens a fixed arrival tolerance (build slot, surround slot) to at
## least one tick of the unit's movement, so a fast unit cannot step across a
## tolerance band without ever being inside it.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")

## Cap = smallest moving unit radius * CAP_NUM / CAP_DEN.
const CAP_NUM := 3
const CAP_DEN := 4
## Never split finer than this (fixed-point units), whatever the data says.
const MIN_CAP := Fixed.SCALE / 10
## Most sub-steps per tick (bounds the cost of absurd speeds).
const MAX_SUBSTEPS := 8

var _world_ref: WeakRef
var _cap := -1


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## Per-sub-step length cap (fixed-point), fixed on first use from the data.
func cap() -> int:
	if _cap < 0:
		var smallest := 0
		for ud in _world_ref.get_ref().data.units.values():
			if ud.speed > 0 and ud.radius > 0 and (smallest == 0 or ud.radius < smallest):
				smallest = ud.radius
		_cap = maxi(MIN_CAP, smallest * CAP_NUM / CAP_DEN) if smallest > 0 else Fixed.SCALE
	return _cap


## Where a ground unit at `from` ends when it steps toward `to` this tick.
func advance(u: Entity, from: Vector2i, to: Vector2i, ignore_id: int) -> Vector2i:
	var w = _world_ref.get_ref()
	var dx := to.x - from.x
	var dy := to.y - from.y
	var c := cap()
	var len2 := dx * dx + dy * dy
	if len2 <= c * c:
		return w._terrain_step(from, w._collide_static(u, from, to, ignore_id))
	var n := mini(MAX_SUBSTEPS, Fixed.isqrt(len2) / c + 1)
	var at := from
	for i in range(1, n + 1):
		var want := Vector2i(from.x + dx * i / n, from.y + dy * i / n)
		var got: Vector2i = w._terrain_step(at, w._collide_static(u, at, want, ignore_id))
		at = got
		if got != want:
			break
	return at


## A fixed tolerance, widened to one tick of `u`'s movement when it is faster.
static func reach(u: Entity, tolerance: int) -> int:
	return maxi(tolerance, u.speed)
