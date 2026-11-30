## Per-part posing for insect_rig.gd: head, abdomen, feelers, leg IK, flight.
extends "res://scripts/models/insect_rig/rig_base.gd"


func _strike_env() -> float:
	var t := 1.0 - _strike
	if _strike <= 0.0:
		return 0.0
	return t / 0.18 if t < 0.18 else pow(1.0 - (t - 0.18) / 0.82, 2.0)


func _strike_env_raw() -> float:
	return 1.0 if _strike > 0.0 else 0.0


func _pose_head(idle: float, _back: float, _env: float, _style: String) -> void:
	if head < 0:
		return
	var t: Transform3D = _rest[head]
	var yaw := sin(_time * 0.6 * _temper) * 0.12 * idle + clampf(_omega * 0.12, -0.3, 0.3)
	var pitch := sin(_time * 0.9) * 0.04 * idle
	pitch -= _ap.head_pitch
	yaw += _ap.head_yaw
	if _cargo_amount > 0:
		pitch -= 0.08   # head low under the load
	if _fidget == "look":
		yaw += _fidget_val * _fidget_env()
	elif _fidget == "groom":
		pitch -= 0.35 * _fidget_env()
	if _hit > 0.0:
		yaw += sin(_hit * 20.0) * 0.08 * _hit
	if _dead:
		pitch += minf(_death_t * 2.0, 1.0) * 0.3
		yaw += _twitch(0) * 0.15
	skeleton.set_bone_pose(head, Transform3D(t.basis * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), t.origin))


func _pose_abdomen(_idle: float, _back: float, _env: float, _style: String) -> void:
	if abdomen < 0:
		return
	var t: Transform3D = _rest[abdomen]
	var breathe := 1.0 + sin(_time * 2.2 * _temper) * 0.03
	var sway := sin(_phase * TAU + PI * 0.5) * 0.07 * _blend
	var curl: float = _ap.curl
	if _fidget == "abdomen":
		curl -= 0.35 * _fidget_env()
	if _dead:
		curl += minf(_death_t * 1.5, 1.0) * 0.45 + _twitch(3) * 0.1
	var pump: float = 1.0 + _ap.pump
	skeleton.set_bone_pose(abdomen, Transform3D(
			t.basis * Basis(Vector3.UP, sway) * Basis(Vector3.RIGHT, curl) * Basis.from_scale(Vector3(breathe * pump, breathe * pump, 1.0)),
			t.origin))


func _pose_feelers(idle: float, back: float, _env: float, _style: String) -> void:
	for i in antennae.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		var t: Transform3D = _rest[antennae[i]]
		# Walking ants tap the ground ahead; idle ones sweep slowly.
		var sweep := sin(_time * (2.2 + i * 0.7) * _temper + i * 1.7) * 0.22 * idle \
				+ sin(_phase * TAU * 2.0 + i * PI) * 0.18 * _blend
		var lift := -back * 0.3 + sin(_time * 1.3 + i) * 0.05
		if _fidget == "antennae":
			sweep += sin(_fidget_t * 14.0 + i * 2.0) * 0.4 * _fidget_env()
		elif _fidget == "groom":
			lift += 0.5 * _fidget_env()
		if _dead:
			lift += 0.4 * minf(_death_t, 1.0)
			sweep = _twitch(10 + i) * 0.3
		skeleton.set_bone_pose(antennae[i], Transform3D(
				t.basis * Basis(Vector3.UP, side * sweep * 0.6) * Basis(Vector3.RIGHT, lift), t.origin))
		if i < funiculi.size() and funiculi[i] >= 0:
			var ft: Transform3D = _rest[funiculi[i]]
			var bend := sin(_time * 1.7 + i * 2.1) * 0.15 * idle + sin(_phase * TAU * 2.0 + i) * 0.12 * _blend
			skeleton.set_bone_pose(funiculi[i], Transform3D(ft.basis * Basis(Vector3.RIGHT, bend), ft.origin))
	for i in mandibles.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		var t: Transform3D = _rest[mandibles[i]]
		var open := (0.5 + 0.5 * sin(_time * 1.7 * _temper + i)) * 0.25 * idle
		open += _ap.jaw
		if _dead:
			open = 0.6 + _twitch(20 + i) * 0.3
		skeleton.set_bone_pose(mandibles[i], Transform3D(
				t.basis * Basis(Vector3.UP, side * maxf(open, -0.2) * mandible_open), t.origin))


func _pose_legs(body_xf: Transform3D, speed: float, _back: float, _env: float, _style: String) -> void:
	var inv := body_xf.affine_inverse()
	var sp := maxf(speed, 0.2)
	for leg in legs:
		var q := fposmod(_phase + leg.offset, 1.0)
		var swing := q >= 0.5
		if swing and not leg.swinging:
			leg.lift = leg.foot
		leg.swinging = swing
		if swing:
			var s := (q - 0.5) / 0.5
			# Ground velocity under this foot: body velocity plus turning.
			# Steps land along the body axis: the sideways part of the body
			# velocity (residual slide while the yaw catches up, crowd
			# shoves) is damped so feet never reach out crabwise.
			var v := Vector3(_vel.x * SIDE_STEP, 0.0, _vel.z) + Vector3(0, _omega, 0).cross(leg.rest_foot)
			var ahead := v / sp * stride * ((1.0 - s) * 0.5 + 0.25)
			var target := leg.rest_foot + Vector3(ahead.x, 0.0, ahead.z)
			var e := s * s * (3.0 - 2.0 * s)
			leg.foot = leg.lift.lerp(target, e)
			leg.foot.y = leg.lift.y * (1.0 - e) + sin(s * PI) * step_height * (0.4 + 0.6 * _blend)
			if s >= 0.999:
				leg.foot.y = 0.0
		var foot := leg.foot
		# Overrides: rearing front legs, grooming leg.
		var w := 0.0
		var raise := Vector3.ZERO
		if leg.pair == 0:
			var mine: bool = _ap.leg_side == 0.0 or signf(leg.side) == signf(_ap.leg_side)
			var lift: float = _ap.raise_front if mine else 0.0
			var slam: float = _ap.slam if mine else 0.0
			w = maxf(maxf(lift, slam), front_raise)
			# Raised high on the wind-up; a slam drives the foot down ahead.
			raise = leg.rest_foot + Vector3(0, 0.3 * (1.0 - slam), -0.1 - (_ap.reach if mine else 0.0))
		if _fidget == "groom" and leg.pair == 0 and leg.side == _fidget_side:
			w = maxf(w, _fidget_env())
			raise = Vector3(leg.side * 0.06, 0.24, leg.rest_foot.z - 0.02)
		if w > 0.0:
			foot = foot.lerp(raise, w)
		_solve_leg(leg, inv * foot)


## Two-bone IK in the leg's vertical plane. The hip yaws toward the foot,
## the femur/tibia bend with the knee up, the tarsus keeps a fixed angle to
## the ground so the foot "stands" on its claws.
func _solve_leg(leg: Leg, foot_body: Vector3) -> void:
	var d := foot_body - leg.hip_pos
	var yaw := atan2(-d.z, d.x)
	var hd := Vector2(d.x, d.z).length()
	var f := Vector2(hd, d.y)
	var ta := leg.tarsus_angle
	var tarsus_v := Vector2(cos(-ta), sin(-ta)) * leg.l3
	var t := f - tarsus_v
	var c := leg.coxa
	var ct := t - c
	var dist := clampf(ct.length(), absf(leg.l1 - leg.l2) + 0.01, (leg.l1 + leg.l2) * 0.999)
	var base := ct.angle()
	var cos_a := clampf((leg.l1 * leg.l1 + dist * dist - leg.l2 * leg.l2) / (2.0 * leg.l1 * dist), -1.0, 1.0)
	var a1 := base + acos(cos_a)
	var knee := c + Vector2(cos(a1), sin(a1)) * leg.l1
	var a2 := (t - knee).angle()
	var tib_end := knee + Vector2(cos(a2), sin(a2)) * leg.l2
	var a3 := (f - tib_end).angle()
	skeleton.set_bone_pose(leg.hip, Transform3D(Basis(Vector3.UP, yaw), leg.hip_pos))
	_set_rot_z(leg.femur, a1)
	_set_rot_z(leg.tibia, a2 - a1)
	_set_rot_z(leg.tarsus, a3 - a2)


# --- flight ---

## Hover with an upward-only bob (the client places the origin at flight
## height), pitch into acceleration, bank into turns; wings flap always.
func _pose_flight(delta: float) -> void:
	_blend = move_toward(_blend, clampf(Vector2(_vel.x, _vel.z).length() / full_walk_speed, 0.0, 1.0), delta * 3.0)
	var idle := 1.0 - _blend
	var kind := _strike_kind if _strike > 0.0 else _windup_kind
	var style := melee_style if kind == "melee" else ranged_style
	var back := _windup * (1.0 - _strike_env_raw())
	var env := _strike_env()
	var bt: Transform3D = _rest[body]
	var bob := (0.5 + 0.5 * sin(_time * 2.4 * _temper)) * hover_bob + (0.5 + 0.5 * sin(_time * 5.1)) * hover_bob * 0.2
	var pos := bt.origin + Vector3(0, bob, 0)
	var pitch := -0.3 * _blend + clampf(_accel.z * 0.06, -0.2, 0.2) + sin(_time * 1.7) * 0.04 * idle
	# Bank into the turn like a flyer (turning left lowers the left wing).
	var roll := clampf(_omega * 0.25, -0.45, 0.45) + sin(_time * 1.1) * 0.06 * idle
	pitch += _ap.pitch
	roll += _ap.roll
	pos += _ap.body
	if _hit > 0.0:
		var wob := sin((1.0 - _hit) * PI * 3.0) * _hit
		pos += _hit_dir * 0.1 * wob
		roll += _hit_dir.x * 0.4 * wob
	var flap_scale := 1.0
	if _dead:
		# Drop out of the sky, bounce once, end on its back.
		if position.y > 0.0:
			_fall_v += 9.8 * delta
			position.y = maxf(position.y - _fall_v * delta, 0.0)
			if position.y == 0.0:
				_fall_v = -_fall_v * 0.25 if absf(_fall_v) > 2.0 else 0.0
				if _fall_v != 0.0:
					position.y = 0.001
		flap_scale = clampf(1.0 - _death_t * 1.5, 0.0, 1.0)
		var c := smoothstep(0.0, 0.7, _death_t)
		roll = lerpf(roll, _death_roll, c)
		pos.y = lerpf(pos.y, bt.origin.y * 0.4, smoothstep(0.3, 1.0, _death_t)) - smoothstep(2.0, 3.4, _death_t) * 0.1
	skeleton.set_bone_pose(body, Transform3D(Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) * bt.basis, pos))
	var beat := _time * flap_hz * TAU
	for w in wings:
		var flap: float = (sin(beat + w.lag) * flap_amp + w.bias) * flap_scale + (1.0 - flap_scale) * 0.1
		(w.pivot as Node3D).basis = Basis(Vector3.UP, w.yaw) * Basis(Vector3.BACK, flap)
	for i in legs.size():
		var leg := legs[i]
		var dangle := sin(_time * 2.0 + leg.offset * 7.0 + leg.rest_yaw) * 0.08
		var trail := -leg.side * 0.3 * _blend
		skeleton.set_bone_pose(leg.hip, Transform3D(Basis(Vector3.UP, leg.rest_yaw + trail), leg.hip_pos))
		if _dead:
			var tw := _twitch(30 + i)
			_set_rot_z(leg.femur, 0.6 + tw * 0.4)
			_set_rot_z(leg.tibia, -2.0 - tw * 0.4)
			_set_rot_z(leg.tarsus, -1.0)
		else:
			_set_rot_z(leg.femur, -0.55 + dangle - _blend * 0.2)
			_set_rot_z(leg.tibia, -0.9 + dangle * 0.5)
			_set_rot_z(leg.tarsus, -0.5)
	_pose_head(idle, back, env, style)
	_pose_abdomen(idle, back, env, style)
	_pose_feelers(idle, back, env, style)
