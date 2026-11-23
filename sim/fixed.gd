## Integer fixed-point helpers.
##
## Sim state never holds floats: integer math is bit-identical on every CPU and
## compiler, which replays and lockstep multiplayer depend on. Floats appear only
## at the edges (data loading, rendering) and are converted with from_float/to_float.
extends RefCounted

## Fixed-point units per world unit (1 world unit = 1 metre in the client).
const SCALE := 1000


## Load-time only. Never call this on values produced during a tick.
static func from_float(v: float) -> int:
	return int(roundf(v * SCALE))


static func to_float(v: int) -> float:
	return float(v) / SCALE


## Floor of the square root, integers only (Newton's method).
static func isqrt(n: int) -> int:
	if n < 2:
		return maxi(n, 0)
	var x := n
	var y := (x + 1) / 2
	while y < x:
		x = y
		y = (x + n / x) / 2
	return x


static func dist(a: Vector2i, b: Vector2i) -> int:
	var dx := b.x - a.x
	var dy := b.y - a.y
	return isqrt(dx * dx + dy * dy)


## Moves `from` toward `to` by at most `step`. Integer division truncates toward
## zero in GDScript, so the result is deterministic.
static func step_toward(from: Vector2i, to: Vector2i, step: int) -> Vector2i:
	var d := dist(from, to)
	if d <= step:
		return to
	var dx := to.x - from.x
	var dy := to.y - from.y
	return Vector2i(from.x + dx * step / d, from.y + dy * step / d)


# --- Time ---

## Sim ticks per second. Data files speak in seconds; the sim speaks in ticks.
const TICK_RATE := 20


## Load-time only. Rounds to the nearest tick, never below one.
static func seconds_to_ticks(seconds: float) -> int:
	return maxi(1, int(roundf(seconds * TICK_RATE)))


## Load-time only. World units per second -> fixed-point units per tick.
static func speed_per_tick(units_per_second: float) -> int:
	return int(roundf(units_per_second * SCALE / TICK_RATE))
