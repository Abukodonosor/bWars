## Procedural animation for the insect models, posing the bones of one
## skinned mesh (see skin_builder.gd). No baked clips.
##
## Ground units walk with planted feet: each foot is pinned to the ground
## while in stance and swings to a predicted landing spot, then a two-bone IK
## (femur/tibia, tarsus held at a fixed angle) bends the leg to reach it. So
## feet never skate, whatever speed or turn rate the sim produces. Legs work
## in two alternating groups (ant tripod, spider alternating tetrapod).
##
## Motion is read from the node's own movement (auto_speed): the client only
## moves and turns the model from interpolated sim state, the rig derives
## velocity, acceleration and turn rate from that. With auto_speed off it
## walks on a virtual treadmill at `move_speed` (gallery turntables).
##
## Actions, callable by the client from sim state:
##   set_windup(amount 0..1, kind)  attack wind-up held while cooling down
##   strike(kind)                   the hit itself, then recover
##   hit(from_dir, strength)        flinch away from a blow, flash
##   die() -> seconds               collapse, twitch, dissolve; then free it
## kind is "melee" or "ranged" ("" = the unit's default).
## Forward is -Z, up is +Y, origin on the ground.
extends Node3D

const Mat := preload("res://scripts/models/chitin_materials.gd")
const FxParams := preload("res://scripts/models/fx_params.gd")
const Anims := preload("res://scripts/models/attack_anims.gd")
const Defaults := preload("res://scripts/models/attack_defaults.gd")
const FoodLooks := preload("res://scripts/models/food_looks.gd")
const WorkAnims := preload("res://scripts/models/work_anims.gd")
const KitW := preload("res://scripts/models/mesh_kit.gd")

## Ground speed in world units/s. Written every frame when auto_speed is on.
@export var move_speed := 0.0
@export var auto_speed := true
## Ground distance (model units) covered by one full gait cycle.
@export var stride := 0.5
## Fraction of sideways body velocity a swinging foot reaches for (1 =
## crab walk, 0 = steps strictly along the body axis).
const SIDE_STEP := 0.25
@export var step_height := 0.09
## Speed at which the walk pose is fully blended in (model units/s).
@export var full_walk_speed := 0.5
@export var bob_amp := 0.018
## Kept for API compatibility with the old node rig (gallery sets these).
@export var swing_amp := 0.42
@export var lift_amp := 0.38

## This unit's attack animation (attack_anims.gd), set from its SPEC.
var attack_anim := ""
## Kept for older callers; the animation id decides the motion now.
var melee_style := "bite"
var ranged_style := "spray"
var default_kind := "melee"
var mandible_open := 0.3
## Siege units (catapults): deploy when attacking (body settles, sacs
## swell), pack up a few seconds after the last shot; a payload node (the
## loaded shot) hides on firing and reloads during recovery; steam or silk
## puffs at the muzzle (model space) on each shot.
var siege := false
var payload: Node3D
var muzzle := Vector3.ZERO
## Fallback animation data (attack_defaults.gd): per-unit timing from the
## data attack, and the muzzle bone and offset ranged shots leave from.
var attack_timing := {}
var muzzle_bone := ""
var muzzle_offset := Vector3.ZERO
var _deploy := 0.0
var _since_shot := 99.0

## Front legs held up permanently (0..1): the Matriarch's threat posture.
var front_raise := 0.0

## Flight (bees). When `flying`, legs dangle, the body hovers and banks, wings flap.
var flying := false
var flap_hz := 22.0
var flap_amp := 0.85
var hover_bob := 0.06

var skeleton: Skeleton3D
var mesh: MeshInstance3D
## Bone indices filled by the builder (-1 = absent).
var body := -1
var head := -1
var abdomen := -1
var mandibles: Array[int] = []
var antennae: Array[int] = []      ## scape (or palp base) bones
var funiculi: Array[int] = []      ## antenna elbow bones, same order
var legs: Array[Leg] = []
## Flyer wings: {pivot: Node3D, yaw, bias, lag}. Wings are separate nodes on
## a BoneAttachment3D (their vein shader needs unskinned local positions).
var wings: Array[Dictionary] = []

var _rest: Array[Transform3D] = []
var _time := 0.0
var _phase := 0.0
var _blend := 0.0
var _settle := false
var _restep := 0.0
var _vel := Vector3.ZERO        ## local, model units/s
var _vel_prev := Vector3.ZERO
var _accel := Vector3.ZERO
var _omega := 0.0               ## yaw rate, rad/s
var _prev_xf := Transform3D.IDENTITY
var _has_prev := false
var _ground_delta: Variant = null

var _windup := 0.0
var _windup_target := 0.0
var _windup_kind := "melee"
var _strike := 0.0              ## 1 while a strike/recovery plays, else 0
var _strike_kind := "melee"
var _strike_t := -1.0           ## seconds since the damage frame (-1 = none)
var _cast := 0.0                ## channel amount for play_cast (0..1)
var _cast_target := 0.0
var _cast_release := -1.0       ## seconds since the cast released
var _ap = Anims.AttackPose.new()
var _windup_dur := 0.0          ## sim windup seconds (0 = unknown)
var _pre_s := 0.0               ## strike progress reached during the windup
var _trail_pts := PackedVector3Array()

## Work (play_work): gesture kind, its fade-in weight and cycle phase.
## work_style picks the faction's gestures ("ant", "spider", "bee").
var work_style := "ant"
var _work := ""
var _work_w := 0.0
var _work_ph := 0.0
var _drop_t := -1.0
## Cargo (set_cargo): what is carried and how much (drives a heavier walk).
var _cargo_kind := ""
var _last_cargo := ""
## Race whose food this worker carries (food_looks.gd); "" = the generic bundle.
var food_look := ""
var _cargo_amount := 0
var _cargo_node: MeshInstance3D
static var _cargo_meshes: Dictionary = {}
static var _cargo_mats: Dictionary = {}
var _hit := 0.0
var _hit_dir := Vector3.ZERO
var _flash := 0.0
var _flash_shown := 0.0

var _dead := false
var _death_t := 0.0
var _death_roll := 0.0
var _death_y0 := 0.0
var _fall_v := 0.0
var _dissolve_shown := 0.0
var _twitch_seed := 0.0

var _still_frames := 0

## Personality: idle fidgets differ per unit so crowds do not move in sync.
var _temper := 1.0
var _fidget := ""
var _fidget_t := 0.0
var _fidget_dur := 0.0
var _fidget_next := 2.0
var _fidget_side := 1.0
var _fidget_val := 0.0


class Leg:
	var hip := 0
	var femur := 0
	var tibia := 0
	var tarsus := 0
	var hip_pos := Vector3.ZERO     ## in body space
	var coxa := Vector2.ZERO        ## femur root in the leg plane (out, up)
	var l1 := 0.2
	var l2 := 0.2
	var l3 := 0.1
	var tarsus_angle := 0.6         ## below horizontal, outward
	var rest_foot := Vector3.ZERO   ## model space, on the ground
	var rest_yaw := 0.0
	var side := 1.0
	var pair := 0
	var offset := 0.0               ## gait group: 0 or 0.5
	var foot := Vector3.ZERO
	var lift := Vector3.ZERO
	var swinging := false
	var raise := Vector3.ZERO       ## override target (grooming, rearing)
	var raise_w := 0.0


## Call once after the builder registered bones and legs.
func finalize() -> void:
	_rest.clear()
	for i in skeleton.get_bone_count():
		_rest.append(skeleton.get_bone_rest(i))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_time = rng.randf() * 10.0
	_temper = rng.randf_range(0.75, 1.3)
	_fidget_next = rng.randf_range(1.0, 5.0)
	_twitch_seed = rng.randf() * 100.0
	for leg in legs:
		leg.foot = leg.rest_foot
		leg.lift = leg.rest_foot
	_pose(0.0)


## Model-factory hook: recolour team accents after instancing.
func set_team_color(color: Color) -> void:
	Mat.retint(self, color)


## `amount` is the sim windup's progress (0..1). With `duration` (the sim's
## windup seconds) the strike motion is placed at the end of the windup so
## the lunge peaks exactly on the sim's hit event.
func set_windup(amount: float, kind := "", duration := 0.0) -> void:
	_windup_target = clampf(amount, 0.0, 1.0)
	if amount > 0.0:
		_windup_kind = kind if kind != "" else default_kind
	if duration > 0.0:
		_windup_dur = duration
		_windup = _windup_target   # follow the sim exactly, no easing lag
	elif amount <= 0.0:
		_windup_dur = 0.0


func strike(kind := "") -> void:
	_strike_kind = kind if kind != "" else (_windup_kind if _windup > 0.2 else default_kind)
	_strike = 1.0
	# The lunge already played inside a timed windup: the hit event is the
	# peak, so go straight into recovery. Otherwise play the whole strike.
	_strike_t = float(_timing().strike) if _pre_s > 0.6 else 0.0
	_since_shot = 0.0
	if siege or _strike_kind == "ranged":
		_muzzle_puff()
	_pre_s = 0.0
	_windup_target = 0.0
	_windup = 0.0
	_windup_dur = 0.0


## Hook for the client: "windup" holds the wind-up, "strike" plays the hit
## on the damage frame (then recovers), "cancel" drops the wind-up.
func play_attack(kind := "", phase := "strike") -> void:
	match phase:
		"windup": set_windup(1.0, kind)
		"cancel": set_windup(0.0)
		_: strike(kind)


## Hook for abilities: "start" channels (rise, forelegs up), "cast" releases.
## Called as play_cast(kind) by the spell VFX manager (starts the cast) and
## as play_cast(ability, phase) by combat_fx.
func play_cast(_ability := "", phase := "start") -> void:
	if phase == "start":
		_cast_target = 1.0
	else:
		_cast_target = 0.0
		_cast_release = 0.0


## Work gesture from the worker's sim state: "gather_minerals",
## "gather_food", "build", "repair", "drop" (one-shot hop at a drop-off) or
## "" to stop. Plays while the unit stands still; walking fades it out.
func play_work(kind := "") -> void:
	if kind == "drop":
		_drop_t = 0.0
		if _last_cargo == "food" and food_look != "":
			FoodLooks.delivery(self)
		return
	if kind != _work:
		_work = kind
		_work_ph = randf()   # staggered: a crew never moves in lockstep


func work_kind() -> String:
	return _work


## Whether this unit has a gesture for `kind` (tests, tools).
func has_work(kind: String) -> bool:
	return WorkAnims.has(kind) and WorkAnims.registered(kind, work_style)


## Shows what the worker carries: "minerals" (a crystal shard) or "food"
## (a bundle), sized by `amount`; "" or 0 hides it. Ants hold it in the
## mandibles, spiders and bees on the back. Carrying makes the walk heavier.
func set_cargo(kind := "", amount := 0) -> void:
	if kind == _cargo_kind and amount == _cargo_amount:
		return
	_cargo_kind = kind
	_cargo_amount = amount
	if kind != "":
		_last_cargo = kind
	var show := kind != "" and amount > 0
	if show and _cargo_node == null and skeleton != null:
		var mount := BoneAttachment3D.new()
		mount.name = "CargoMount"
		skeleton.add_child(mount)
		mount.bone_name = "Head" if work_style == "ant" and skeleton.find_bone("Head") >= 0 else "Body"
		_cargo_node = MeshInstance3D.new()
		_cargo_node.name = "Cargo"
		mount.add_child(_cargo_node)
	if _cargo_node == null:
		return
	_cargo_node.visible = show
	if not show:
		return
	var own_food := kind == "food" and food_look != ""
	_cargo_node.mesh = FoodLooks.cargo_mesh(food_look) if own_food else _cargo_mesh(kind)
	_cargo_node.material_override = FoodLooks.cargo_mat(food_look) if own_food else _cargo_mat(kind)
	var s := 0.7 + 0.5 * clampf(amount / 10.0, 0.0, 1.0)
	var at := Vector3(0, -0.04, -0.42) if work_style == "ant" else Vector3(0, 0.16, 0.12)
	_cargo_node.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), at)


func cargo() -> Dictionary:
	return {"kind": _cargo_kind, "amount": _cargo_amount,
		"visible": _cargo_node != null and _cargo_node.visible}


static func _cargo_mesh(kind: String) -> Mesh:
	if not _cargo_meshes.has(kind):
		if kind == "minerals":
			_cargo_meshes[kind] = KitW.crystal(0.06, 0.16, 6)
		else:
			_cargo_meshes[kind] = KitW.ellipsoid(Vector3(0.08, 0.07, 0.09), Callable(), 0.8, 8, 10)
	return _cargo_meshes[kind]


static func _cargo_mat(kind: String) -> Material:
	if not _cargo_mats.has(kind):
		_cargo_mats[kind] = Mat.glow(Color(0.25, 0.7, 1.0), 0.4, {"base_color": Color(0.1, 0.45, 0.85), "roughness": 0.1}) \
				if kind == "minerals" else Mat.chitin(Color(0.6, 0.15, 0.2), Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.8,
				"pitting": 0.6, "pit_scale": 30.0, "translucency": 0.5})
	return _cargo_mats[kind]


## Cast cancelled or channel ended (spell VFX manager): drop the pose.
func stop_cast() -> void:
	_cast_target = 0.0


## How hard this unit's hits knock the victim (attack_anims impact).
func attack_impact() -> float:
	return float(_timing().get("impact", 1.0))


func _timing() -> Dictionary:
	return attack_timing if not attack_timing.is_empty() else Anims.timing(_anim_id())


## World point ranged shots start from (combat_fx spawns projectiles here).
func muzzle_world() -> Vector3:
	return Defaults.muzzle_world(self)


func _anim_id() -> String:
	if attack_anim != "":
		return attack_anim
	return "worker_nip"


## `from_dir`: world direction the blow came FROM (attacker -> victim reversed
## is fine too, only the axis matters for the flinch). Zero = no direction.
func hit(from_dir := Vector3.ZERO, strength := 1.0) -> void:
	var xb := global_basis if is_inside_tree() else basis
	var d := xb.inverse() * from_dir if from_dir != Vector3.ZERO else Vector3.ZERO
	d.y = 0.0
	_hit_dir = -d.normalized() * clampf(strength, 0.2, 1.5) if d.length() > 0.001 else Vector3.ZERO
	_hit = 1.0
	_flash = maxf(_flash, 0.8 * clampf(strength, 0.4, 1.0))


func is_dead() -> bool:
	return _dead


## Starts the death animation. Returns how long until the caller may free it.
func die() -> float:
	if _dead:
		return maxf(3.4 - _death_t, 0.1)
	if lod != Lod.FULL:
		# A frozen far statue must come back to play its death.
		set_lod(Lod.FULL)
	_dead = true
	_death_t = 0.0
	var r := randf()
	# Dead insects often end on their backs, legs curled: the iconic pose.
	_death_roll = (PI * 0.92 if r < 0.4 else randf_range(0.9, 1.5)) * (1.0 if randf() < 0.5 else -1.0)
	_death_y0 = position.y
	_fall_v = 0.0
	return 3.4


## Level of detail, set by the client's LOD manager (entity_views.gd):
## FULL poses every frame, HALF every other frame, STATUE and HIDDEN stop
## processing entirely (a far unit is drawn as an instanced statue, an
## off-screen one not at all). Tools without a manager stay at FULL.
enum Lod { FULL, HALF, STATUE, HIDDEN }
var lod := Lod.FULL
var _skip_acc := 0.0
var _frame := 0


func set_lod(level: int) -> void:
	if level == lod or _dead:
		return
	var was_frozen := lod >= Lod.STATUE
	lod = level
	var frozen := level >= Lod.STATUE
	set_process(not frozen)
	if mesh != null:
		mesh.visible = level != Lod.STATUE
	if was_frozen and not frozen:
		# Back from a freeze: forget the stale previous transform and re-plant
		# the feet under the body instead of dragging them across the map.
		_has_prev = false
		_skip_acc = 0.0
		for leg in legs:
			leg.foot = leg.rest_foot
			leg.lift = leg.rest_foot
			leg.swinging = false


func _process(delta: float) -> void:
	_skip_acc += delta
	_frame += 1
	if lod == Lod.HALF and _frame % 2 == 0 and not _dead:
		return
	delta = _skip_acc
	_skip_acc = 0.0
	if auto_speed:
		var xf := global_transform
		if _has_prev:
			_ground_delta = xf.affine_inverse() * _prev_xf
		_prev_xf = xf
		_has_prev = true
	_pose(delta)


## Static mesh of this model standing at rest (legs planted), built once per
## template from the bone poses: far units are drawn as instanced statues of
## it, no skinning and no animation. Cached in the template dictionary.
func statue_mesh() -> ArrayMesh:
	var tmpl: Dictionary = get_meta("template", {})
	if tmpl.is_empty() or skeleton == null:
		return null
	if tmpl.has("statue"):
		return tmpl.statue
	# Pose at rest: run the rig once with no motion so the legs solve IK.
	var keep_dead := _dead
	_pose(0.0)
	var n := skeleton.get_bone_count()
	var pose_g: Array[Transform3D] = []
	var rest_g: Array[Transform3D] = []
	pose_g.resize(n)
	rest_g.resize(n)
	for i in n:
		var parent := skeleton.get_bone_parent(i)
		var pl := skeleton.get_bone_pose(i)
		var rl := skeleton.get_bone_rest(i)
		pose_g[i] = pl if parent < 0 else pose_g[parent] * pl
		rest_g[i] = rl if parent < 0 else rest_g[parent] * rl
	var skinning: Array[Transform3D] = []
	skinning.resize(n)
	for i in n:
		skinning[i] = pose_g[i] * rest_g[i].affine_inverse()
	var src: ArrayMesh = mesh.mesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		for k in v.size():
			var xf := skinning[bones[k * 4]]
			v[k] = xf * v[k]
			nr[k] = (xf.basis * nr[k]).normalized()
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = nr
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		out.surface_set_name(s, src.surface_get_name(s))
	_dead = keep_dead
	tmpl.statue = out
	return out


## Statue mesh with this unit's (team) materials baked into its surfaces, so
## one MultiMesh can draw every far unit of the same type and team.
func statue_for_team() -> ArrayMesh:
	var base := statue_mesh()
	if base == null:
		return null
	var tmpl: Dictionary = get_meta("template")
	if not tmpl.has("statues_by_mats"):
		tmpl.statues_by_mats = {}
	var key := ""
	for s in mesh.mesh.get_surface_count():
		var m := mesh.get_surface_override_material(s)
		key += str(m.get_rid().get_id() if m != null else 0) + ","
	if not tmpl.statues_by_mats.has(key):
		var copy := base.duplicate() as ArrayMesh
		for s in copy.get_surface_count():
			copy.surface_set_material(s, mesh.get_surface_override_material(s))
		tmpl.statues_by_mats[key] = copy
	return tmpl.statues_by_mats[key]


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


func _strike_env() -> float:
	var t := 1.0 - _strike
	if _strike <= 0.0:
		return 0.0
	return t / 0.18 if t < 0.18 else pow(1.0 - (t - 0.18) / 0.82, 2.0)


func _strike_env_raw() -> float:
	return 1.0 if _strike > 0.0 else 0.0


func _pose_head(idle: float, back: float, env: float, style: String) -> void:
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


func _pose_abdomen(idle: float, back: float, env: float, style: String) -> void:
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


func _pose_feelers(idle: float, back: float, env: float, style: String) -> void:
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


func _pose_legs(body_xf: Transform3D, speed: float, back: float, env: float, style: String) -> void:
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


func _set_rot_z(bone: int, angle: float) -> void:
	skeleton.set_bone_pose(bone, Transform3D(Basis(Vector3.BACK, angle), _rest[bone].origin))


func _is_still() -> bool:
	return _blend < 0.01 and _restep <= 0.0 and fmod(_phase, 0.5) < 0.001 and _windup <= 0.0 \
			and _strike <= 0.0 and _hit <= 0.0 and _fidget == "" and _work_w <= 0.0 and _drop_t < 0.0


# --- death ---

## Twitch signal for limb `k`: sharp spasms that thin out over time.
func _twitch(k: int) -> float:
	var t := _death_t
	var rate := 7.0 + k * 1.3
	var spasm := maxf(sin(t * rate + _twitch_seed + k * 2.3), 0.0)
	spasm = pow(spasm, 6.0)
	var fade := clampf(1.0 - (t - 0.3) / 2.2, 0.0, 1.0)
	return spasm * fade * (1.0 if fmod(k, 2.0) == 0.0 else -1.0)


func _death_body(pos: Vector3, pitch: float, roll: float) -> Array:
	var t := _death_t
	var bt: Transform3D = _rest[body]
	# 0..0.2 s jolt, then collapse and roll over by 0.8 s.
	var jolt := sin(clampf(t / 0.2, 0.0, 1.0) * PI) * 0.05
	var c := smoothstep(0.15, 0.8, t)
	var low := bt.origin.y * (0.35 if absf(_death_roll) < 2.0 else 0.55)
	pos.y = lerpf(pos.y + jolt, low, c) - smoothstep(2.0, 3.4, t) * 0.12
	roll = lerpf(roll, _death_roll, c) + _twitch(1) * 0.05
	pitch = lerpf(pitch, 0.08, c) + _twitch(2) * 0.04
	return [pos, pitch, roll, 0.0]


func _pose_dead_legs() -> void:
	var c := smoothstep(0.1, 0.9, _death_t)
	for i in legs.size():
		var leg := legs[i]
		# Legs fold in toward the body: femur up, tibia tucked, tarsus curled.
		var tw := _twitch(30 + i)
		skeleton.set_bone_pose(leg.hip, Transform3D(Basis(Vector3.UP, leg.rest_yaw + tw * 0.2), leg.hip_pos))
		_set_rot_z(leg.femur, lerpf(-0.3, 0.9, c) + tw * 0.4)
		_set_rot_z(leg.tibia, lerpf(-1.2, -2.2, c) - tw * 0.5)
		_set_rot_z(leg.tarsus, lerpf(-0.6, -1.3, c))


func _update_shader_fx() -> void:
	if mesh == null:
		return
	if absf(_flash - _flash_shown) > 0.01:
		_flash_shown = _flash
		FxParams.set_param(mesh, "hit_flash", _flash)
	var dis := smoothstep(2.0, 3.3, _death_t) if _dead else 0.0
	if absf(dis - _dissolve_shown) > 0.005:
		_dissolve_shown = dis
		FxParams.set_param(mesh, "dissolve", dis)


# --- idle fidgets ---

func _update_fidget(delta: float) -> void:
	if _fidget != "":
		_fidget_t += delta
		if _fidget_t >= _fidget_dur or _blend > 0.3 or _windup > 0.05 or _strike > 0.0:
			_fidget = ""
		return
	if _blend > 0.1 or _windup > 0.0:
		return
	_fidget_next -= delta * _temper
	if _fidget_next > 0.0:
		return
	var kinds := ["look", "antennae", "abdomen"] if flying else ["look", "groom", "antennae", "shift", "abdomen", "look"]
	_fidget = kinds[randi() % kinds.size()]
	_fidget_t = 0.0
	_fidget_dur = randf_range(1.0, 2.2) if _fidget != "groom" else randf_range(1.6, 2.6)
	_fidget_side = 1.0 if randf() < 0.5 else -1.0
	_fidget_val = randf_range(0.25, 0.55) * _fidget_side
	_fidget_next = randf_range(2.5, 7.0)
	if _fidget == "shift":
		_restep = 0.5


func _fidget_env() -> float:
	if _fidget == "":
		return 0.0
	var t := clampf(_fidget_t / maxf(_fidget_dur, 0.01), 0.0, 1.0)
	return smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.75, 1.0, t))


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
