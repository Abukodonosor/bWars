## Rig state shared by every layer of insect_rig.gd: tunables, bone indices,
## animation state, the Leg record and the small pose helpers.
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


func _timing() -> Dictionary:
	return attack_timing if not attack_timing.is_empty() else Anims.timing(_anim_id())


## World point ranged shots start from (combat_fx spawns projectiles here).
func muzzle_world() -> Vector3:
	return Defaults.muzzle_world(self)


func _anim_id() -> String:
	if attack_anim != "":
		return attack_anim
	return "worker_nip"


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
