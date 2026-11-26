## Rig for segmented bodies (centipedes, millipedes, velvet worms): the
## trunk is a chain of segment bones behind Body that curls into turns and,
## with `undulate` > 0, swims in a travelling S-wave while it walks. That
## bend is what makes "a chain of segments" read from the RTS camera.
##
## Everything else (gait, IK, attacks, work, death) is the base insect rig.
## Leg hips are Body-space positions there, so before each frame's solve we
## move every hip to where its segment now is; the planted feet stay put.
extends "res://scripts/models/insect_rig.gd"

## Segment bones, front to back (Body itself is segment 0 and not listed).
var segments: Array[int] = []
## Per leg (same order as `legs`): 0 = rides Body, k = rides segments[k - 1].
var leg_segment: Array[int] = []
## Leg hip in its segment's rest space (filled by finalize()).
var _hip_local: Array[Vector3] = []
## S-wave amplitude in radians per joint at full walk (0 = rigid trunk).
var undulate := 0.0
## Segments per wavelength.
var wave_len := 6.0
## Trunk curl per joint for a 1 rad/s turn.
var turn_bend := 0.12
var _curl := 0.0


func finalize() -> void:
	super()
	_hip_local.clear()
	for i in legs.size():
		var k: int = leg_segment[i] if i < leg_segment.size() else 0
		_hip_local.append(_chain_rest(k).affine_inverse() * legs[i].hip_pos)


## Rest transform of segment k (0 = Body) in Body space.
func _chain_rest(k: int) -> Transform3D:
	var xf := Transform3D.IDENTITY
	for i in k:
		xf = xf * _rest[segments[i]]
	return xf


func _pose(delta: float) -> void:
	_pose_segments(delta)
	super(delta)


func _pose_segments(delta: float) -> void:
	if segments.is_empty():
		return
	var live := 0.0 if _dead else 1.0
	_curl = lerpf(_curl, clampf(_omega, -2.5, 2.5) * turn_bend * live, clampf(delta * 6.0, 0.0, 1.0))
	var amp := undulate * (_blend + 0.15 * (1.0 - _blend)) * live
	var chain := Transform3D.IDENTITY
	var chains: Array[Transform3D] = [chain]
	for i in segments.size():
		var wave := sin(_phase * TAU * 0.5 - float(i + 1) / wave_len * TAU + _time * 0.6 * (1.0 - _blend)) * amp
		# Dead: the trunk slumps into a loose curl, tail twitching.
		var slump := (minf(_death_t * 0.8, 1.0) * 0.12 + _twitch(40 + i) * 0.05) if _dead else 0.0
		var t: Transform3D = _rest[segments[i]]
		var pose := Transform3D(t.basis * Basis(Vector3.UP, -_curl + wave + slump), t.origin)
		skeleton.set_bone_pose(segments[i], pose)
		chain = chain * pose
		chains.append(chain)
	for i in legs.size():
		var k: int = leg_segment[i] if i < leg_segment.size() else 0
		if k > 0 and i < _hip_local.size():
			legs[i].hip_pos = chains[k] * _hip_local[i]
