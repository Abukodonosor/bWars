## Client-side flight paths for projectiles. The sim flies every shot in a
## straight line at its projectile speed and reports projectile_spawned
## (pos, aim, speed) and projectile_impact; the client draws the shape:
## catapults a high parabola, archers a shallow one, globs a lob. The shot
## always lands exactly on the sim's aim point when the sim's flight time is
## up, so visuals and damage agree.
extends RefCounted

## Default apex heights (world units) when the data has no arc_height.
const SIEGE_ARC := 4.0
const BARB_ARC := 0.35
const GLOB_ARC := 0.22   ## times the distance (old lob look)


## Point on a parabola from `a` to `b` peaking `h` above the straight line
## at t = 0.5. t is the flight progress 0..1 (clamped).
static func arc_point(a: Vector3, b: Vector3, h: float, t: float) -> Vector3:
	t = clampf(t, 0.0, 1.0)
	return a.lerp(b, t) + Vector3(0, 4.0 * h * t * (1.0 - t), 0)


## Velocity (world units per unit of t) along the same parabola: its
## direction orients slim projectiles (arrows point where they fly).
static func arc_tangent(a: Vector3, b: Vector3, h: float, t: float) -> Vector3:
	return (b - a) + Vector3(0, 4.0 * h * (1.0 - 2.0 * t), 0)


## Seconds the sim takes to fly from `a` to `b` at `speed` world units/s
## (ground distance, as the sim measures it).
static func flight_time(a: Vector3, b: Vector3, speed: float) -> float:
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	return d / maxf(speed, 0.01)


## Apex height for a shot: the unit's data arc_height if it has one, else
## by trajectory: ballistic (siege) a high arc, pierce barbs a shallow one.
static func arc_height(trajectory: String, data_height: float, dist: float, style: String) -> float:
	if data_height > 0.0:
		return data_height
	if trajectory == "ballistic" or style == "boulder" or style == "acid_shell" or style == "silk_ball":
		return maxf(SIEGE_ARC, dist * 0.35)
	if style == "barb":
		return BARB_ARC + dist * 0.03
	return dist * GLOB_ARC
