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


## Floor of the square root. The float sqrt is only a starting guess: the
## integer correction loops make the result the exact floor on every CPU, so
## nothing float-dependent reaches sim state. It is the hot path of movement
## (distances), and this is ~10x faster than pure Newton in GDScript.
static func isqrt(n: int) -> int:
	if n < 2:
		return maxi(n, 0)
	var x := int(sqrt(float(n)))
	while x * x > n:
		x -= 1
	while (x + 1) * (x + 1) <= n:
		x += 1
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


# --- Angles ---
# Facing is an integer angle in 1/ANGLE_FULL turns: 0 points along +x, a
# quarter turn (ANGLE_FULL / 4) along +y. In the client that is +x and +z.

const ANGLE_FULL := 4096
const ANGLE_HALF := ANGLE_FULL / 2
const ANGLE_QUARTER := ANGLE_FULL / 4
## Scale of sin_of / cos_of results (1.0 == TRIG_ONE).
const TRIG_ONE := 16384

## Quarter-wave sine table, built once with integer-only Taylor series so it
## is bit-identical everywhere (libm sin is not guaranteed to be).
static var _sin_q: PackedInt32Array = PackedInt32Array()


static func _build_sin_table() -> void:
	const S := 1 << 30
	# pi/2 at scale 2^30.
	const HALF_PI := 1686629713
	_sin_q.resize(ANGLE_QUARTER + 1)
	for a in ANGLE_QUARTER + 1:
		var x := HALF_PI * a / ANGLE_QUARTER
		var term := x
		var sum := x
		for k in range(1, 12):
			term = -term * x / S * x / S / ((2 * k) * (2 * k + 1))
			sum += term
		_sin_q[a] = (sum * TRIG_ONE + S / 2) / S
	_sin_q[ANGLE_QUARTER] = TRIG_ONE


## Wraps any integer angle into [0, ANGLE_FULL).
static func wrap_angle(a: int) -> int:
	return a & (ANGLE_FULL - 1)


static func sin_of(a: int) -> int:
	if _sin_q.is_empty():
		_build_sin_table()
	a = a & (ANGLE_FULL - 1)
	if a <= ANGLE_QUARTER:
		return _sin_q[a]
	if a <= ANGLE_HALF:
		return _sin_q[ANGLE_HALF - a]
	if a <= ANGLE_HALF + ANGLE_QUARTER:
		return -_sin_q[a - ANGLE_HALF]
	return -_sin_q[ANGLE_FULL - a]


static func cos_of(a: int) -> int:
	return sin_of(a + ANGLE_QUARTER)


## Integer atan2: the angle of vector (x, y), 0 for the zero vector. Octant
## reduction plus a binary search on the sine table (exact to one table step).
static func atan2i(y: int, x: int) -> int:
	if x == 0 and y == 0:
		return 0
	var ax := absi(x)
	var ay := absi(y)
	var swap := ay > ax
	var lo_v := ay if not swap else ax
	var hi_v := ax if not swap else ay
	# Smallest a in [0, 512] with tan(a) >= lo/hi, i.e. sin(a)*hi >= lo*cos(a).
	var lo := 0
	var hi := ANGLE_FULL / 8
	if _sin_q.is_empty():
		_build_sin_table()
	while lo < hi:
		var mid := (lo + hi) / 2
		if _sin_q[mid] * hi_v >= lo_v * _sin_q[ANGLE_QUARTER - mid]:
			hi = mid
		else:
			lo = mid + 1
	var a := lo
	if swap:
		a = ANGLE_QUARTER - a
	if x < 0:
		a = ANGLE_HALF - a
	if y < 0:
		a = ANGLE_FULL - a
	return a & (ANGLE_FULL - 1)


## Signed shortest turn from `from` to `to`, in [-ANGLE_HALF, ANGLE_HALF).
static func angle_diff(from: int, to: int) -> int:
	return ((to - from + ANGLE_HALF) & (ANGLE_FULL - 1)) - ANGLE_HALF


## Client-side only: facing -> radians (0 = +x, counter-clockwise toward +y).
static func angle_to_radians(a: int) -> float:
	return float(a) * TAU / ANGLE_FULL


## Load-time only. Degrees per second -> angle units per tick (at least 1).
static func turn_rate_per_tick(degrees_per_second: float) -> int:
	return maxi(1, int(roundf(degrees_per_second * ANGLE_FULL / 360.0 / TICK_RATE)))


## Load-time only. World units per second^2 -> fixed-point units per tick^2.
static func accel_per_tick(units_per_second_sq: float) -> int:
	return maxi(1, int(roundf(units_per_second_sq * SCALE / (TICK_RATE * TICK_RATE))))
