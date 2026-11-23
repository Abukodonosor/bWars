## Procedural animation for the insect models: walk cycle and idle, driven by
## ground speed. No baked clips: the builder registers pivots here and this
## script poses them every frame.
##
## Speed comes from the node's own movement by default (auto_speed), so the
## renderer only has to move the model; set `auto_speed = false` and write
## `move_speed` to drive it explicitly (e.g. from interpolated sim velocity).
## Forward is -Z (Godot convention, so look_at() faces the move direction).
extends Node3D

const Mat := preload("res://scripts/models/chitin_materials.gd")

## Ground speed in world units/s. Written every frame when auto_speed is on.
@export var move_speed := 0.0
@export var auto_speed := true
## Distance covered by one full gait cycle. Ties leg rate to speed so feet do
## not skate: a faster unit just cycles faster.
@export var stride := 0.55
## Speed at which the walk pose is fully blended in.
@export var full_walk_speed := 0.6
@export var swing_amp := 0.42     ## Leg swing (radians).
@export var lift_amp := 0.38      ## Leg lift (radians).
@export var bob_amp := 0.025      ## Body bob (world units, before model scale).

## Registered by the builder. `legs` entries: {pivot, yaw, side, phase}.
var body: Node3D
var head: Node3D
var abdomen: Node3D
var legs: Array[Dictionary] = []
var antennae: Array[Node3D] = []
var mandibles: Array[Node3D] = []   ## Mandibles or fangs; rotate about Y to open.
var mandible_open := 0.25

## Flight (bees, wasps). When `flying`, legs dangle instead of walking, the
## body hovers and banks, and wings flap. `wings` entries: {pivot, bias}.
var flying := false
var wings: Array[Dictionary] = []
var shadow: Node3D                           ## Ground blob; stays on the ground.
var flap_hz := 22.0                          ## Real bees ~200 Hz; this just reads.
var flap_amp := 0.85
var hover_bob := 0.06

var _phase := 0.0
var _blend := 0.0
var _time := 0.0
var _attack := 0.0
var _last_pos := Vector3.ZERO
var _has_last := false
var _body_y := 0.0
var _rest: Dictionary = {}   ## Node -> rest Transform3D
var _shadow_scale := Vector3.ONE


## Call once after the builder has filled the pivots.
func finalize() -> void:
	# Desync crowds: identical units should not breathe in lockstep.
	_time = randf() * 10.0
	_phase = randf() * TAU
	for n: Node3D in [body, head, abdomen] + antennae + mandibles:
		if n:
			_rest[n] = n.transform
	_body_y = body.position.y if body else 0.0
	_shadow_scale = shadow.scale if shadow else Vector3.ONE
	_pose(0.0)


## Model-factory hook: recolour team accents after instancing.
func set_team_color(color: Color) -> void:
	Mat.retint(self, color)


## Flyers: body height above the origin in world units. The origin (and the
## blob shadow) stays on the ground, so the client should pass the data's
## flight_height here and NOT also raise the root, or the unit flies double.
func set_hover_height(world_height: float) -> void:
	if not flying or body == null:
		return
	var t: Transform3D = _rest[body]
	t.origin.y = world_height / maxf(scale.y, 0.001)
	_rest[body] = t
	body.position.y = t.origin.y


func get_hover_height() -> float:
	return (_rest[body] as Transform3D).origin.y * scale.y if flying and body else 0.0


## Quick lunge + mandible snap. Purely cosmetic.
func strike() -> void:
	_attack = 1.0


func _process(delta: float) -> void:
	if auto_speed:
		var p := global_position
		if _has_last and delta > 0.0:
			var v := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length() / delta
			# Smooth so render-interpolation jitter does not flicker the gait.
			move_speed = lerpf(move_speed, v, clampf(delta * 10.0, 0.0, 1.0))
		_last_pos = p
		_has_last = true
	_pose(delta)


func _pose(delta: float) -> void:
	_time += delta
	var s := absf(move_speed) / maxf(scale.x, 0.001)   # speed in model space
	_blend = move_toward(_blend, clampf(s / full_walk_speed, 0.0, 1.0), delta * 4.0)
	_phase = fmod(_phase + s / stride * TAU * delta, TAU)
	_attack = maxf(_attack - delta / 0.35, 0.0)
	var idle := 1.0 - _blend
	var atk := sin(_attack * PI)
	if flying:
		_pose_flight(idle, atk)
		return

	for leg in legs:
		var ph: float = _phase + leg.phase
		var swing := sin(ph) * swing_amp * _blend
		var lift := maxf(cos(ph), 0.0) * lift_amp * _blend
		# Idle: a slow, small weight shift so standing units look alive.
		swing += sin(_time * 1.3 + leg.phase * 2.0 + leg.yaw) * 0.03 * idle
		var pivot: Node3D = leg.pivot
		pivot.basis = Basis(Vector3.UP, leg.yaw + leg.side * swing) * Basis(Vector3.BACK, lift)

	if body:
		var t: Transform3D = _rest[body]
		var bob := sin(_phase * 2.0) * bob_amp * _blend + sin(_time * 2.0) * 0.006 * idle
		var roll := sin(_phase) * 0.05 * _blend
		body.transform = Transform3D(Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, -atk * 0.12),
				t.origin + Vector3(0, bob, -atk * 0.12))
	if head:
		var t: Transform3D = _rest[head]
		var yaw := sin(_time * 0.6) * 0.18 * idle + sin(_phase) * 0.05 * _blend
		var pitch := sin(_time * 0.9) * 0.05 * idle - atk * 0.25
		head.transform = Transform3D(t.basis * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch),
				t.origin)
	if abdomen:
		var t: Transform3D = _rest[abdomen]
		var breathe := 1.0 + sin(_time * 2.2) * 0.035
		var sway := sin(_phase + PI * 0.5) * 0.08 * _blend
		abdomen.transform = Transform3D(
				t.basis * Basis(Vector3.UP, sway).scaled(Vector3(breathe, breathe, 1.0)), t.origin)
	for i in antennae.size():
		var a := antennae[i]
		var t: Transform3D = _rest[a]
		var side := 1.0 if i % 2 == 0 else -1.0
		var flick := sin(_time * (3.0 + i) + i * 1.7) * 0.18 * idle + sin(_phase * 2.0) * 0.1 * _blend
		a.transform = Transform3D(
				t.basis * Basis(Vector3.RIGHT, flick) * Basis(Vector3.UP, side * flick * 0.5), t.origin)
	for i in mandibles.size():
		var m := mandibles[i]
		var t: Transform3D = _rest[m]
		var side := 1.0 if i % 2 == 0 else -1.0
		var open := (0.5 + 0.5 * sin(_time * 1.7)) * 0.4 * idle + atk
		m.transform = Transform3D(t.basis * Basis(Vector3.UP, side * open * mandible_open), t.origin)


## Hover: bob and slow sway when idle; pitch nose-down and bank into the
## turn-free forward lean when moving. Wings flap every frame regardless.
func _pose_flight(idle: float, atk: float) -> void:
	var bob := sin(_time * 2.4) * hover_bob + sin(_time * 5.1) * hover_bob * 0.2
	if body:
		var t: Transform3D = _rest[body]
		var pitch := -0.32 * _blend + sin(_time * 1.7) * 0.04 * idle - atk * 0.35
		var roll := sin(_time * 1.1) * 0.06 * idle + sin(_phase) * 0.04 * _blend
		body.transform = Transform3D(Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch),
				t.origin + Vector3(0, bob, -atk * 0.25))
		if shadow:
			# Higher = smaller, softer blob; keeps the flyer visually grounded.
			var k := 1.0 - bob * 1.5
			shadow.scale = _shadow_scale * k
	var beat := _time * flap_hz * TAU
	for w in wings:
		var pivot: Node3D = w.pivot
		var flap: float = sin(beat + w.lag) * flap_amp + w.bias
		pivot.basis = Basis(Vector3.UP, w.yaw) * Basis(Vector3.BACK, flap)
	for leg in legs:
		# Legs hang and trail back with speed, with a lazy dangle.
		var pivot: Node3D = leg.pivot
		var dangle: float = sin(_time * 2.0 + leg.phase + leg.yaw) * 0.08
		pivot.basis = Basis(Vector3.UP, leg.yaw - leg.side * 0.35 * _blend) \
				* Basis(Vector3.BACK, -0.5 + dangle)
	if head:
		var t: Transform3D = _rest[head]
		head.transform = Transform3D(t.basis * Basis(Vector3.UP, sin(_time * 0.8) * 0.15 * idle), t.origin)
	if abdomen:
		var t: Transform3D = _rest[abdomen]
		# Abdomen pumps while flying, curls under to sting on attack.
		var pump := sin(_time * 3.0) * 0.05 + atk * 0.6 + 0.12 * _blend
		abdomen.transform = Transform3D(t.basis * Basis(Vector3.RIGHT, pump), t.origin)
	for i in antennae.size():
		var a := antennae[i]
		var t: Transform3D = _rest[a]
		a.transform = Transform3D(t.basis * Basis(Vector3.RIGHT, sin(_time * 3.5 + i) * 0.12 - 0.15 * _blend),
				t.origin)
