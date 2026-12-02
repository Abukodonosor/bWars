## AttackPose and the ant attack animations for attack_anims.gd (looked up by
## name through attack_anims.gd, so they stay on its inheritance chain).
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


# --- ants ---

## Worker: small head dip and a quick nip; barely moves the body.
static func _worker_nip(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.body.z = w * 0.03 - h * 0.06
	p.head_pitch = -w * 0.15 + h * 0.25
	p.jaw = w * 0.7 - h * 0.2


## Nurse: head tilts up, a gentle squeeze of the gaster, fluid spat forward.
static func _nurse_fluid_spit(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.head_pitch = -w * 0.3 + h * 0.15
	p.pump = w * 0.12 + h * 0.08
	p.body.z = w * 0.02 + h * 0.03
	p.jaw = w * 0.4


## Jelly Carrier: rears slightly and squeezes the sac, a pulse spreading out.
static func _jelly_sac_squeeze(w: float, s: float, _r: float, _h: float, p: AttackPose) -> void:
	var pulse := sin(s * PI) if s > 0.0 else 0.0
	p.pitch = w * 0.16
	p.body.y = w * 0.05 - pulse * 0.03
	p.curl = w * 0.6
	p.pump = w * 0.3 + pulse * 0.25
	p.raise_front = w * 0.2


## Broodling: twitchy, tiny repeated nibble.
static func _broodling_nibble(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
	var twitch := sin(s * PI * 4.0) * 0.5 + 0.5 if s > 0.0 else 0.0
	p.head_pitch = -w * 0.3 + h * 0.15 + twitch * 0.1
	p.jaw = w * 0.5 + twitch * 0.4
	p.body.z = w * 0.04 - h * 0.05


## Soldier: mandible bite with a head lunge and a body bob.
static func _soldier_bite(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.body.z = w * 0.07 - h * 0.15
	p.body.y = -h * 0.03 + w * 0.01
	p.pitch = w * 0.14 - h * 0.12
	p.head_pitch = -w * 0.3 + h * 0.35
	p.jaw = w * 1.1 - h * 0.35


## Major: overhead jaw crush: head reared high, then slammed down.
static func _major_crush(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.35 - h * 0.25
	p.body.y = w * 0.06 - h * 0.05
	p.body.z = w * 0.04 - h * 0.08
	p.head_pitch = -w * 0.7 + h * 0.8
	p.jaw = w * 1.4 - h * 0.4
	p.raise_front = w * 0.4


## Runner: a quick double snap of the trap jaws, body darting.
static func _runner_double_snap(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
	var snaps := absf(sin(s * PI * 2.0)) if s > 0.0 else 0.0
	p.body.z = w * 0.04 - h * 0.1
	p.head_pitch = h * 0.15
	p.head_yaw = sin(s * PI * 2.0) * 0.12 if s > 0.0 else 0.0
	p.jaw = w * 1.3 + snaps * 1.2 - h * 0.6


## Spitter: rear back, sac bulges, acid spat forward with a recoil.
static func _spitter_acid(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.22 - h * 0.06
	p.body.y = w * 0.04
	p.body.z = w * 0.05 + h * 0.06
	p.curl = w * 1.3 + h * 0.2
	p.pump = w * 0.18 - h * 0.1
	p.head_pitch = -w * 0.2 + h * 0.1


## Fire spitter: two pulses of flame from a gaster pumped under the body.
static func _fire_spitter_burst(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
	var pulses := absf(sin(s * PI * 2.0)) if s > 0.0 else 0.0
	p.pitch = w * 0.12 + h * 0.15
	p.body.z = w * 0.03 + pulses * 0.05 + h * 0.05
	p.curl = w * 1.5 + pulses * 0.25
	p.pump = w * 0.25 + pulses * 0.15 - h * 0.1
	p.roll = sin(s * PI * 2.0) * 0.05 if s > 0.0 else 0.0


## Bullet ant: gaster swings forward under the body, a sting thrust.
static func _bullet_sting(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.curl = w * 1.1 + h * 0.9
	p.body.z = w * 0.05 - h * 0.12
	p.body.y = w * 0.05 - h * 0.04
	p.pitch = -w * 0.15 + h * 0.1
	p.head_pitch = -h * 0.2


## Rhino beetle: head dips low, then the horn tosses up and back.
static func _beetle_horn_toss(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.head_pitch = w * 0.45 - h * 0.9
	p.pitch = -w * 0.15 + h * 0.25
	p.body.z = w * 0.06 - h * 0.18
	p.body.y = h * 0.04


## Queen: rises regally on her hind legs, both forelegs up, a royal bite.
static func _queen_royal_strike(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.4 - h * 0.15
	p.body.y = w * 0.1 - h * 0.04
	p.raise_front = w * 1.0 + h * 0.3
	p.head_pitch = -w * 0.25 + h * 0.5
	p.jaw = w * 1.0 - h * 0.3
	p.body.z = -h * 0.12


## Winged queen: fast lunging slash with a quick sting curl.
static func _queen_hybrid_slash(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.yaw = w * 0.2 - h * 0.35
	p.body.z = w * 0.05 - h * 0.2
	p.curl = h * 0.7
	p.head_pitch = h * 0.3
	p.jaw = w * 1.2 - h * 0.4
	p.roll = -h * 0.12


## Empress: rears high, forelegs slam down, jaws crush.
static func _queen_apex_slam(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.5 - h * 0.3
	p.body.y = w * 0.12 - h * 0.08
	p.raise_front = w * 1.0
	p.slam = h
	p.reach = h * 0.12
	p.head_pitch = -w * 0.4 + h * 0.7
	p.jaw = w * 1.4 - h * 0.5

