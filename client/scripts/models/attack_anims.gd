## Attack animations, one function per unit attack. Each unit's SPEC names
## its animation ("attack_anim"); the rig plays it from sim state:
##   windup   0..1, ramped over the sim's attack_windup time
##   strike   0..1 over the animation's own strike time, starting on the
##            damage frame (attack_hit / projectile_spawned)
##   recover  0..1 over its recovery time
## A function writes offsets into an AttackPose (body, head, jaws, abdomen,
## front legs). Timings and impact (how hard the victim flinches) live in
## ANIMS. Different units must not share an animation unless listed in
## SHARED (the model test enforces it).
extends "res://scripts/models/attack_anims/anims_spiders.gd"


## id -> {strike: s, recover: s, impact: victim flinch strength}
const ANIMS := {
	"worker_nip": {"strike": 0.16, "recover": 0.24, "impact": 0.6},
	"broodling_nibble": {"strike": 0.1, "recover": 0.18, "impact": 0.4},
	"soldier_bite": {"strike": 0.2, "recover": 0.32, "impact": 1.0},
	"major_crush": {"strike": 0.26, "recover": 0.5, "impact": 1.5},
	"runner_double_snap": {"strike": 0.24, "recover": 0.2, "impact": 0.7},
	"spitter_acid": {"strike": 0.22, "recover": 0.4, "impact": 0.8},
	"fire_spitter_burst": {"strike": 0.3, "recover": 0.42, "impact": 0.9},
	"bullet_sting": {"strike": 0.18, "recover": 0.36, "impact": 1.2},
	"beetle_horn_toss": {"strike": 0.3, "recover": 0.55, "impact": 1.6},
	"queen_royal_strike": {"strike": 0.28, "recover": 0.5, "impact": 1.3},
	"queen_hybrid_slash": {"strike": 0.18, "recover": 0.3, "impact": 1.1},
	"queen_apex_slam": {"strike": 0.32, "recover": 0.6, "impact": 1.8},
	"spiderling_fang": {"strike": 0.18, "recover": 0.3, "impact": 0.8},
	"hatchling_nip": {"strike": 0.12, "recover": 0.2, "impact": 0.4},
	"weaver_web_shot": {"strike": 0.24, "recover": 0.4, "impact": 0.5},
	"widow_rear_bite": {"strike": 0.22, "recover": 0.45, "impact": 1.1},
	"trapdoor_ambush_lunge": {"strike": 0.16, "recover": 0.45, "impact": 1.3},
	"tarantula_slam_bite": {"strike": 0.34, "recover": 0.6, "impact": 1.8},
	"matriarch_veil_strike": {"strike": 0.28, "recover": 0.5, "impact": 1.3},
	"matriarch_hybrid_lash": {"strike": 0.22, "recover": 0.32, "impact": 1.2},
	"matriarch_apex_crush": {"strike": 0.34, "recover": 0.6, "impact": 1.9},
	"bee_sting": {"strike": 0.16, "recover": 0.3, "impact": 0.7},
	"bee_fighter_dive_sting": {"strike": 0.2, "recover": 0.4, "impact": 1.0},
	"bee_queen_sting": {"strike": 0.24, "recover": 0.45, "impact": 1.2},
	"leech_latch": {"strike": 0.26, "recover": 0.5, "impact": 0.9},
	# Siege: a slow, heavy firing cycle with a long reload.
	"bombardier_mortar": {"strike": 0.2, "recover": 0.9, "impact": 0.6},
	"slinger_sling": {"strike": 0.24, "recover": 0.85, "impact": 0.6},
	"catapult_lob": {"strike": 0.22, "recover": 1.0, "impact": 0.7},
	# Healers (Agent K): they never attack; these are their heal gestures.
	"nurse_fluid_spit": {"strike": 0.18, "recover": 0.3, "impact": 0.0},
	"jelly_sac_squeeze": {"strike": 0.3, "recover": 0.45, "impact": 0.0},
	"silk_wrap_bind": {"strike": 0.22, "recover": 0.35, "impact": 0.0},
	"cocoon_spin": {"strike": 0.34, "recover": 0.5, "impact": 0.0},
}

## Units allowed to share an animation (id -> reason). Empty on purpose.
const SHARED := {}

static var _script: GDScript
## Generic fallbacks (attack_defaults.gd) for units without a fitting own animation.
const Generic := preload("res://scripts/models/attack_defaults_poses.gd")


static func _self() -> GDScript:
	if _script == null:
		_script = load("res://scripts/models/attack_anims.gd")
	return _script


static func has(id: String) -> bool:
	return ANIMS.has(id) or Generic.ANIMS.has(id)


static func timing(id: String) -> Dictionary:
	return ANIMS.get(id, Generic.ANIMS.get(id, ANIMS["worker_nip"]))


## Fills `p` for animation `id`. `back` is the windup (0..1); `s` the strike
## progress and `r` the recovery progress (each 0..1, both 0 when idle).
static func pose(id: String, back: float, s: float, r: float, p: AttackPose) -> void:
	p.clear()
	var f := "_" + id
	var target: Object = _self()
	if Generic.ANIMS.has(id):
		target = Generic
	elif not ANIMS.has(id):
		f = "_worker_nip"
	# Windup fades out as the strike begins.
	var w := back * (1.0 - smoothstep(0.0, 0.3, s)) if r <= 0.0 else 0.0
	var h := _hit(s, r)
	target.call(f, w, s, r, h, p)
	_exaggerate(p)


## Readable from the RTS camera: every animation's motion is scaled up so
## the anticipation pulls the body back ~35% of its length and the strike
## lunges well past rest, with bigger head, jaw and leg arcs. Clamped so no
## pose tears the model apart.
static func _exaggerate(p: AttackPose) -> void:
	p.body = Vector3(clampf(p.body.x * 2.5, -0.3, 0.3), clampf(p.body.y * 3.0, -0.2, 0.3), clampf(p.body.z * 5.0, -0.6, 0.45))
	p.pitch = clampf(p.pitch * 1.8, -0.8, 0.9)
	p.roll *= 1.6
	p.yaw = clampf(p.yaw * 1.8, -0.7, 0.7)
	p.head_pitch = clampf(p.head_pitch * 1.6, -1.0, 1.1)
	p.head_yaw *= 1.8
	p.jaw = clampf(p.jaw * 1.35, -0.4, 1.9)
	p.curl *= 1.2
	p.pump *= 1.5
	p.reach *= 2.5


## Spell-cast gesture for play_cast(): rise, forelegs up, head back while
## channelling (`w`), a forward release on the cast (`h`).
static func cast_pose(w: float, h: float, p: AttackPose) -> void:
	p.clear()
	p.pitch = w * 0.3 - h * 0.15
	p.body.y = w * 0.06
	p.raise_front = w * 0.8
	p.head_pitch = -w * 0.35 + h * 0.2
	p.jaw = w * 0.6
	p.body.z = -h * 0.06


## Strike envelope: fast rise to the damage frame, eased decay in recovery.
static func _hit(s: float, r: float) -> float:
	if r > 0.0:
		return pow(1.0 - r, 2.0)
	if s <= 0.0:
		return 0.0
	return smoothstep(0.0, 1.0, minf(s / 0.7, 1.0))
