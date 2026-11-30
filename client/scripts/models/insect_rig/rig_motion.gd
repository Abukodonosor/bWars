## Frame posing for insect_rig.gd: motion tracking, gait, ground pose and the
## attack/work clocks.
extends "res://scripts/models/insect_rig/rig_pose.gd"


func _pose(delta: float) -> void:
	_time += delta
	_update_motion(delta)
	_windup = move_toward(_windup, _windup_target, delta * (3.0 if _windup_target > _windup else 6.0))
	_update_attack(delta)
	_hit = maxf(_hit - delta / 0.32, 0.0)
	_flash = maxf(_flash - delta * 7.0, 0.0)
	if not _dead:
		_update_fidget(delta)
	else:
		_death_t += delta
	if flying:
		_pose_flight(delta)
	else:
		_pose_ground(delta)
	_update_shader_fx()


# --- motion ---

## Moves planted feet with the ground (inverse of our own motion) and derives
## smoothed local velocity, acceleration and yaw rate for the poses.
func _update_motion(delta: float) -> void:
	var d: Transform3D
	if _ground_delta != null:
		d = _ground_delta
		_ground_delta = null
		move_speed = lerpf(move_speed, Vector2(d.origin.x, d.origin.z).length() * scale.x / maxf(delta, 1e-4),
				clampf(delta * 10.0, 0.0, 1.0)) if delta > 0.0 else move_speed
	else:
		# Treadmill: the ground slides back under a model walking forward.
		d = Transform3D(Basis.IDENTITY, Vector3(0, 0, move_speed / maxf(scale.x, 1e-3) * delta))
	if _dead:
		return
	if d.origin.length() > stride * 3.0:
		# Teleported (tunnel, spawn): re-plant instead of dragging feet.
		for leg in legs:
			leg.foot = leg.rest_foot
			leg.lift = leg.rest_foot
			leg.swinging = false
		d = Transform3D.IDENTITY
	for leg in legs:
		leg.foot = d * leg.foot
		leg.lift = d * leg.lift
	if delta <= 0.0:
		return
	var v := -d.origin / delta
	v.y = 0.0
	var w := -d.basis.get_euler().y / delta
	var k := clampf(delta * 8.0, 0.0, 1.0)
	_vel = _vel.lerp(v, k)
	_omega = lerpf(_omega, w, k)
	_accel = _accel.lerp((_vel - _vel_prev) / delta, clampf(delta * 5.0, 0.0, 1.0))
	_vel_prev = _vel


## Advances the gait clock: by distance walked and turned, or to finish a
## step (settle) when the unit stops, so it never freezes with a foot in the air.
func _advance_gait(delta: float) -> float:
	var speed := Vector2(_vel.x, _vel.z).length() + absf(_omega) * 0.3
	_blend = move_toward(_blend, clampf(speed / full_walk_speed, 0.0, 1.0), delta * 4.0)
	if speed > 0.04:
		_phase += speed / stride * delta
		_settle = false
		return speed
	# Stopped: if a foot was dragged far from rest (pushed, turned), take a step.
	if _restep <= 0.0:
		for leg in legs:
			if not leg.swinging and leg.foot.distance_to(leg.rest_foot) > stride * 0.45:
				_restep = 0.5
				break
	var frac := fmod(_phase, 0.5)
	if _restep > 0.0 or frac > 0.001:
		var step := delta * 2.2
		if _restep > 0.0:
			_restep -= step
			_phase += step
		else:
			var to_edge := 0.5 - frac
			_phase += minf(step, to_edge)
	return 0.0


func _pose_ground(delta: float) -> void:
	var speed := _advance_gait(delta) if not _dead else 0.0
	var idle := 1.0 - _blend
	var kind := _strike_kind if _strike > 0.0 else _windup_kind
	var style := melee_style if kind == "melee" else ranged_style
	var back := _windup * (1.0 - _strike_env_raw())
	var env := _strike_env()

	# Body: bob with the footfalls, lean into acceleration, bank into turns.
	var bt: Transform3D = _rest[body]
	var pos := bt.origin
	var pitch := 0.0
	var roll := 0.0
	var yaw := 0.0
	var load_k := 1.6 if _cargo_amount > 0 else 1.0
	pos.y += -cos(_phase * TAU * 2.0) * bob_amp * load_k * _blend
	pos.y += sin(_time * 1.9 * _temper) * 0.004 * idle
	pitch += clampf(_accel.z * 0.05, -0.12, 0.12)
	# Lean into the turn (omega > 0 = turning left: left side down).
	roll += clampf(_omega * Vector2(_vel.x, _vel.z).length() * 0.12, -0.12, 0.12)
	roll += sin(_phase * TAU) * 0.025 * _blend
	pos += clampf(_accel.z * 0.012, -0.03, 0.03) * Vector3.BACK
	# Attack: this unit's own animation (attack_anims.gd).
	pos += _ap.body
	pitch += _ap.pitch
	roll += _ap.roll
	yaw += _ap.yaw
	# Hit: shoved away from the blow, a short damped wobble.
	if _hit > 0.0:
		var wob := sin((1.0 - _hit) * PI * 3.0) * _hit
		pos += _hit_dir * 0.14 * wob
		roll += _hit_dir.x * 0.35 * wob
		pitch += -_hit_dir.z * 0.15 * wob
	# Idle fidget: weight shift.
	if _fidget == "shift":
		var e := _fidget_env()
		pos.x += _fidget_side * 0.03 * e
		roll += _fidget_side * 0.06 * e
	elif _fidget == "groom":
		pitch -= 0.1 * _fidget_env()
	if _dead:
		var res := _death_body(pos, pitch, roll)
		pos = res[0]
		pitch = res[1]
		roll = res[2]
		yaw = res[3]
	var bbasis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) * bt.basis
	var body_xf := Transform3D(bbasis, pos)
	skeleton.set_bone_pose(body, body_xf)

	_pose_head(idle, back, env, style)
	_pose_abdomen(idle, back, env, style)
	_pose_feelers(idle, back, env, style)
	if _dead:
		_pose_dead_legs()
	elif _is_still():
		# Standing still: feet are planted and the body barely breathes, so
		# re-solve the legs only every few frames (idle armies are the norm).
		_still_frames += 1
		if _still_frames % 4 == 1:
			_pose_legs(body_xf, speed, back, env, style)
	else:
		_still_frames = 0
		_pose_legs(body_xf, speed, back, env, style)


## 0..1 strike envelope: fast lunge, slower recover.
## Advances the strike/recovery clock and fills the attack pose for this
## frame (from the unit's animation, or the cast gesture while casting).
func _update_attack(delta: float) -> void:
	var tm := _timing()
	var st: float = tm.strike
	var rt: float = tm.recover
	var s := 0.0
	var r := 0.0
	if _strike_t >= 0.0:
		_strike_t += delta
		if _strike_t < st:
			s = _strike_t / st
		elif _strike_t < st + rt:
			s = 1.0
			r = (_strike_t - st) / rt
		else:
			_strike_t = -1.0
	_strike = 1.0 if _strike_t >= 0.0 else 0.0
	_cast = move_toward(_cast, _cast_target, delta * 3.0)
	if _cast_release >= 0.0:
		_cast_release += delta
		if _cast_release > 0.5:
			_cast_release = -1.0
	var attacking := _windup > 0.01 or _strike_t >= 0.0
	_work_w = move_toward(_work_w, 1.0 if _work != "" and _blend < 0.3 and not attacking else 0.0, delta * 4.0)
	if _cast > 0.01 or _cast_release >= 0.0:
		var h := 1.0 - _cast_release / 0.5 if _cast_release >= 0.0 else 0.0
		Anims.cast_pose(_cast, h, _ap)
	elif attacking or _work_w <= 0.0 and _drop_t < 0.0:
		var a := _windup
		if _strike_t < 0.0 and _windup_dur > 0.0 and _windup > 0.0:
			# Anticipation first, the strike motion in the windup's last part.
			var sf := clampf(st / _windup_dur, 0.15, 0.6)
			a = clampf(_windup / (1.0 - sf), 0.0, 1.0)
			_pre_s = clampf((_windup - (1.0 - sf)) / sf, 0.0, 1.0)
			s = _pre_s
		Anims.pose(_anim_id(), a, s, r, _ap)
		_track_trail(s, r)
	if siege:
		_siege_tick(delta, r)
		# Deployed: body settles low and the sacs stay swollen.
		_ap.body.y -= 0.07 * _deploy
		_ap.pump += 0.1 * _deploy
	elif _drop_t >= 0.0:
		_drop_t += delta
		WorkAnims.pose("drop", work_style, clampf(_drop_t / WorkAnims.period("drop"), 0.0, 1.0), 1.0, _ap)
		if _drop_t >= WorkAnims.period("drop"):
			_drop_t = -1.0
	else:
		var before := _work_ph
		_work_ph = fmod(_work_ph + delta / WorkAnims.period(_work), 1.0)
		WorkAnims.pose(_work, work_style, _work_ph, _work_w, _ap)
		var n := WorkAnims.strokes(_work)
		var wrapped := _work_ph < before
		if n > 0 and _work_w > 0.6 and (wrapped or floor(before * n) != floor(_work_ph * n)):
			_work_fx()


## Steam (mortar) or a silk puff (sling) at the muzzle as the shot leaves.
func _muzzle_puff() -> void:
	if not is_inside_tree():
		return
	var Burst: GDScript = load("res://scripts/fx_burst.gd")
	var at := muzzle_world()
	if not siege:
		var fx: Node3D = Burst.call("smoke", at, 0.15)   # a small puff, no ground splat
		if fx != null:
			add_child(fx)
		return
	for i in 2:
		var fx: Node3D = Burst.call("smoke", at + Vector3(randf_range(-0.1, 0.1), 0, randf_range(-0.1, 0.1)), 0.6)
		if fx != null:
			add_child(fx)


## Deploy / pack up and the payload's reload (siege units).
func _siege_tick(delta: float, r: float) -> void:
	_since_shot += delta
	var engaged := _windup > 0.0 or _strike_t >= 0.0 or _since_shot < 3.0
	_deploy = move_toward(_deploy, 1.0 if engaged else 0.0, delta * (1.5 if engaged else 0.8))
	if payload != null:
		var k := 1.0
		if _strike_t >= 0.0:
			k = 0.0 if r <= 0.0 else smoothstep(0.3, 1.0, r)   # fired, then loading
		payload.scale = Vector3.ONE * maxf(k, 0.001)
		payload.visible = k > 0.01


## Records the head's path during a strike and leaves a fading swing trail
## when the recovery starts (fast swings read at RTS distance).
func _track_trail(s: float, r: float) -> void:
	if s > 0.0 and r <= 0.0 and head >= 0 and is_inside_tree():
		var tip := skeleton.global_transform * skeleton.get_bone_global_pose(head) * Vector3(0, 0, -0.25)
		_trail_pts.append(tip)
	elif r > 0.0 and _trail_pts.size() >= 3:
		var Burst: GDScript = load("res://scripts/fx_burst.gd")
		var fx: Node3D = Burst.call("trail", _trail_pts, Color(1.0, 0.95, 0.85))
		if fx != null:
			add_child(fx)
		_trail_pts = PackedVector3Array()
	elif s <= 0.0 and r <= 0.0:
		_trail_pts.clear()


## Throws the current job's particles (chips, juice, dust, silk, resin)
## just in front of the head, on each stroke.
func _work_fx() -> void:
	if not is_inside_tree():
		return
	var Burst: GDScript = load("res://scripts/fx_burst.gd")
	var at := global_transform * Vector3(0, 0.18, -0.5)
	var fx := Burst.call("work", WorkAnims.fx(_work, work_style), at) as Node3D
	if fx != null:
		add_child(fx)
