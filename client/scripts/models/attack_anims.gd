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
extends RefCounted

class AttackPose:
	var body := Vector3.ZERO     ## body offset (model units; -Z forward, +Y up)
	var pitch := 0.0             ## + = nose up
	var roll := 0.0
	var yaw := 0.0
	var head_pitch := 0.0        ## + = head down (into a bite)
	var head_yaw := 0.0
	var jaw := 0.0               ## mandibles/fangs open (0..1.5)
	var curl := 0.0              ## abdomen curled under (+) or raised (-)
	var pump := 0.0              ## abdomen/sac swell (scale - 1)
	var raise_front := 0.0       ## front legs lifted (0..1)
	var reach := 0.0             ## front feet pushed forward (model units)
	var slam := 0.0              ## front feet driven down (0..1)
	var leg_side := 0.0          ## 0 both front legs, +1 right only, -1 left only

	func clear() -> void:
		body = Vector3.ZERO
		pitch = 0.0
		roll = 0.0
		yaw = 0.0
		head_pitch = 0.0
		head_yaw = 0.0
		jaw = 0.0
		curl = 0.0
		pump = 0.0
		raise_front = 0.0
		reach = 0.0
		slam = 0.0
		leg_side = 0.0

	func signature() -> PackedFloat32Array:
		return PackedFloat32Array([body.x, body.y, body.z, pitch, roll, yaw, head_pitch, head_yaw, jaw, curl, pump,
			raise_front, reach, slam, leg_side])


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


# --- ants ---

## Worker: small head dip and a quick nip; barely moves the body.
static func _worker_nip(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.z = w * 0.03 - h * 0.06
	p.head_pitch = -w * 0.15 + h * 0.25
	p.jaw = w * 0.7 - h * 0.2


## Nurse: head tilts up, a gentle squeeze of the gaster, fluid spat forward.
static func _nurse_fluid_spit(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.head_pitch = -w * 0.3 + h * 0.15
	p.pump = w * 0.12 + h * 0.08
	p.body.z = w * 0.02 + h * 0.03
	p.jaw = w * 0.4


## Jelly Carrier: rears slightly and squeezes the sac, a pulse spreading out.
static func _jelly_sac_squeeze(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var pulse := sin(s * PI) if s > 0.0 else 0.0
	p.pitch = w * 0.16
	p.body.y = w * 0.05 - pulse * 0.03
	p.curl = w * 0.6
	p.pump = w * 0.3 + pulse * 0.25
	p.raise_front = w * 0.2


## Broodling: twitchy, tiny repeated nibble.
static func _broodling_nibble(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var twitch := sin(s * PI * 4.0) * 0.5 + 0.5 if s > 0.0 else 0.0
	p.head_pitch = -w * 0.3 + h * 0.15 + twitch * 0.1
	p.jaw = w * 0.5 + twitch * 0.4
	p.body.z = w * 0.04 - h * 0.05


## Soldier: mandible bite with a head lunge and a body bob.
static func _soldier_bite(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.z = w * 0.07 - h * 0.15
	p.body.y = -h * 0.03 + w * 0.01
	p.pitch = w * 0.14 - h * 0.12
	p.head_pitch = -w * 0.3 + h * 0.35
	p.jaw = w * 1.1 - h * 0.35


## Major: overhead jaw crush: head reared high, then slammed down.
static func _major_crush(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.35 - h * 0.25
	p.body.y = w * 0.06 - h * 0.05
	p.body.z = w * 0.04 - h * 0.08
	p.head_pitch = -w * 0.7 + h * 0.8
	p.jaw = w * 1.4 - h * 0.4
	p.raise_front = w * 0.4


## Runner: a quick double snap of the trap jaws, body darting.
static func _runner_double_snap(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var snaps := absf(sin(s * PI * 2.0)) if s > 0.0 else 0.0
	p.body.z = w * 0.04 - h * 0.1
	p.head_pitch = h * 0.15
	p.head_yaw = sin(s * PI * 2.0) * 0.12 if s > 0.0 else 0.0
	p.jaw = w * 1.3 + snaps * 1.2 - h * 0.6


## Spitter: rear back, sac bulges, acid spat forward with a recoil.
static func _spitter_acid(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.22 - h * 0.06
	p.body.y = w * 0.04
	p.body.z = w * 0.05 + h * 0.06
	p.curl = w * 1.3 + h * 0.2
	p.pump = w * 0.18 - h * 0.1
	p.head_pitch = -w * 0.2 + h * 0.1


## Fire spitter: two pulses of flame from a gaster pumped under the body.
static func _fire_spitter_burst(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var pulses := absf(sin(s * PI * 2.0)) if s > 0.0 else 0.0
	p.pitch = w * 0.12 + h * 0.15
	p.body.z = w * 0.03 + pulses * 0.05 + h * 0.05
	p.curl = w * 1.5 + pulses * 0.25
	p.pump = w * 0.25 + pulses * 0.15 - h * 0.1
	p.roll = sin(s * PI * 2.0) * 0.05 if s > 0.0 else 0.0


## Bullet ant: gaster swings forward under the body, a sting thrust.
static func _bullet_sting(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.curl = w * 1.1 + h * 0.9
	p.body.z = w * 0.05 - h * 0.12
	p.body.y = w * 0.05 - h * 0.04
	p.pitch = -w * 0.15 + h * 0.1
	p.head_pitch = -h * 0.2


## Rhino beetle: head dips low, then the horn tosses up and back.
static func _beetle_horn_toss(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.head_pitch = w * 0.45 - h * 0.9
	p.pitch = -w * 0.15 + h * 0.25
	p.body.z = w * 0.06 - h * 0.18
	p.body.y = h * 0.04


## Queen: rises regally on her hind legs, both forelegs up, a royal bite.
static func _queen_royal_strike(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.4 - h * 0.15
	p.body.y = w * 0.1 - h * 0.04
	p.raise_front = w * 1.0 + h * 0.3
	p.head_pitch = -w * 0.25 + h * 0.5
	p.jaw = w * 1.0 - h * 0.3
	p.body.z = -h * 0.12


## Winged queen: fast lunging slash with a quick sting curl.
static func _queen_hybrid_slash(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.yaw = w * 0.2 - h * 0.35
	p.body.z = w * 0.05 - h * 0.2
	p.curl = h * 0.7
	p.head_pitch = h * 0.3
	p.jaw = w * 1.2 - h * 0.4
	p.roll = -h * 0.12


## Empress: rears high, forelegs slam down, jaws crush.
static func _queen_apex_slam(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.5 - h * 0.3
	p.body.y = w * 0.12 - h * 0.08
	p.raise_front = w * 1.0
	p.slam = h
	p.reach = h * 0.12
	p.head_pitch = -w * 0.4 + h * 0.7
	p.jaw = w * 1.4 - h * 0.5


# --- spiders ---

## Spiderling: one front leg stabs forward, then the fangs strike.
static func _spiderling_fang(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.raise_front = w * 0.7
	p.leg_side = 1.0
	p.reach = h * 0.14
	p.slam = h * 0.6
	p.body.z = w * 0.03 - h * 0.1
	p.pitch = w * 0.12 - h * 0.15
	p.jaw = w * 0.8 - h * 0.3


## Silk Healer: forelegs reach out and turn, wrapping the target in silk.
static func _silk_wrap_bind(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var turn := sin(s * PI * 3.0) * 0.5 if s > 0.0 else 0.0
	p.raise_front = w * 0.5 + h * 0.3
	p.reach = h * 0.2
	p.leg_side = turn
	p.curl = -w * 0.4
	p.yaw = turn * 0.08


## Cocoon Tender: abdomen swings low side to side, spinning a cocoon on the ground.
static func _cocoon_spin(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var sway := sin(s * PI * 2.0) if s > 0.0 else 0.0
	p.curl = w * 0.7 + h * 0.4
	p.pump = absf(sway) * 0.15
	p.roll = sway * 0.08
	p.body.y = -w * 0.04
	p.pitch = -w * 0.1


## Hatchling: a quick, weak hop-bite.
static func _hatchling_nip(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.03 + h * 0.05
	p.pitch = -w * 0.12 + h * 0.1
	p.body.z = w * 0.04 - h * 0.06
	p.jaw = w * 0.6 - h * 0.2


## Weaver: abdomen swings up and forward, spinnerets aimed, silk shot.
static func _weaver_web_shot(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.curl = -w * 0.9 - h * 0.3
	p.pitch = -w * 0.18
	p.body.y = w * 0.03
	p.pump = h * 0.12
	p.body.z = h * 0.04


## Widow: rears up high, forelegs spread, then a downward bite.
static func _widow_rear_bite(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.5 - h * 0.35
	p.body.y = w * 0.08 - h * 0.04
	p.raise_front = w * 1.0 - h * 0.5
	p.jaw = w * 1.2 - h * 0.4
	p.body.z = -h * 0.12


## Trapdoor: crouches flat, then an explosive lunge out of the crouch.
static func _trapdoor_ambush_lunge(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.08 + h * 0.03
	p.body.z = w * 0.06 - h * 0.25
	p.pitch = -w * 0.08 + h * 0.2
	p.jaw = w * 0.4 + h * 1.0 - (1.0 - r) * h * 0.4
	p.reach = h * 0.1


## Giant tarantula: both forelegs raised and slammed down, then a fang bite.
static func _tarantula_slam_bite(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.raise_front = w * 1.0
	p.slam = h
	p.reach = h * 0.1
	p.pitch = w * 0.3 - h * 0.25
	p.body.y = w * 0.06 - h * 0.08
	p.body.z = -h * 0.08
	p.jaw = maxf(w * 1.0, h * 1.2) - (r if r > 0.0 else 0.0) * 1.2


## Matriarch: rises with forelegs spread wide behind the veil, fangs drive in.
static func _matriarch_veil_strike(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.45 - h * 0.3
	p.body.y = w * 0.1
	p.raise_front = 1.0 - h * 0.4
	p.reach = w * 0.08
	p.jaw = w * 1.3 - h * 0.3
	p.body.z = -h * 0.14
	p.roll = sin(w * PI) * 0.05


## Silk matriarch: two fast alternating foreleg lashes.
static func _matriarch_hybrid_lash(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	var lash := sin(s * PI * 2.0) if s > 0.0 else 0.0
	p.raise_front = w * 0.8 + absf(lash) * 0.4
	p.leg_side = signf(lash) if s > 0.0 else 0.0
	p.reach = absf(lash) * 0.16
	p.yaw = lash * 0.15
	p.body.z = w * 0.05 - h * 0.08
	p.pitch = w * 0.18 - h * 0.08
	p.jaw = w * 0.9


## Brood mother: rears to full height and crushes down with both forelegs
## and the whole body, fangs last.
static func _matriarch_apex_crush(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.6 - h * 0.45
	p.body.y = w * 0.14 - h * 0.12
	p.raise_front = w * 1.0
	p.slam = h
	p.reach = h * 0.14
	p.jaw = w * 1.5 - h * 0.2
	p.body.z = -h * 0.16


# --- flyers and others ---

## Bee: abdomen curls under and the sting thrusts forward.
static func _bee_sting(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.curl = w * 1.0 + h * 0.5
	p.pitch = w * 0.2 - h * 0.35
	p.body.z = w * 0.06 - h * 0.2


## Bee fighter: a short dive with the sting leading.
static func _bee_fighter_dive_sting(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.curl = w * 1.2 + h * 0.4
	p.pitch = w * 0.3 - h * 0.5
	p.body.y = w * 0.08 - h * 0.12
	p.body.z = -h * 0.25


## Bee queen: hovers up, then a heavy downward sting.
static func _bee_queen_sting(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.y = w * 0.12 - h * 0.1
	p.curl = w * 1.3 + h * 0.3
	p.pitch = -w * 0.1 - h * 0.25
	p.roll = sin(s * PI) * 0.1 if s > 0.0 else 0.0


# --- siege ---

## Bombardier: crouches and plants, the acid sac swells and the mortar tip
## rises; on firing the whole body kicks back and the sac empties.
static func _bombardier_mortar(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.04 + h * 0.03
	p.pitch = -w * 0.1 + h * 0.18
	p.curl = -w * 0.6 - h * 0.25
	p.pump = w * 0.3 - h * 0.35
	p.body.z = h * 0.12
	p.head_pitch = w * 0.1


## Catapult Beetle: braces low, the launch arm cocks back over the abdomen
## while the acid sac swells; on the shot the arm whips over, the sac
## empties and the body kicks back.
static func _catapult_lob(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.05 + h * 0.02
	p.pitch = -w * 0.06 + h * 0.12
	p.curl = w * 0.7 - h * 0.9
	p.pump = w * 0.4 - h * 0.45
	p.body.z = h * 0.14
	p.head_pitch = w * 0.15


## Silk slinger: rears back on its anchored hind legs, forelegs drawing the
## sling up and back; then whips everything forward and releases.
static func _slinger_sling(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.4 - h * 0.35
	p.body.z = w * 0.07 - h * 0.12
	p.body.y = w * 0.04
	p.raise_front = maxf(w, h * 0.6)
	p.reach = -w * 0.14 + h * 0.2
	p.slam = h * 0.4
	p.jaw = w * 0.5


## Leech: front end lifts and latches on with the sucker.
static func _leech_latch(w: float, s: float, r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.35 - h * 0.45
	p.head_pitch = -w * 0.4 + h * 0.5
	p.body.z = w * 0.05 - h * 0.22
	p.pump = h * 0.15
