## Spider, flyer and siege attack animations for attack_anims.gd.
extends "res://scripts/models/attack_anims/anims_ants.gd"


# --- spiders ---

## Spiderling: one front leg stabs forward, then the fangs strike.
static func _spiderling_fang(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.raise_front = w * 0.7
	p.leg_side = 1.0
	p.reach = h * 0.14
	p.slam = h * 0.6
	p.body.z = w * 0.03 - h * 0.1
	p.pitch = w * 0.12 - h * 0.15
	p.jaw = w * 0.8 - h * 0.3


## Silk Healer: forelegs reach out and turn, wrapping the target in silk.
static func _silk_wrap_bind(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
	var turn := sin(s * PI * 3.0) * 0.5 if s > 0.0 else 0.0
	p.raise_front = w * 0.5 + h * 0.3
	p.reach = h * 0.2
	p.leg_side = turn
	p.curl = -w * 0.4
	p.yaw = turn * 0.08


## Cocoon Tender: abdomen swings low side to side, spinning a cocoon on the ground.
static func _cocoon_spin(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
	var sway := sin(s * PI * 2.0) if s > 0.0 else 0.0
	p.curl = w * 0.7 + h * 0.4
	p.pump = absf(sway) * 0.15
	p.roll = sway * 0.08
	p.body.y = -w * 0.04
	p.pitch = -w * 0.1


## Hatchling: a quick, weak hop-bite.
static func _hatchling_nip(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.03 + h * 0.05
	p.pitch = -w * 0.12 + h * 0.1
	p.body.z = w * 0.04 - h * 0.06
	p.jaw = w * 0.6 - h * 0.2


## Weaver: abdomen swings up and forward, spinnerets aimed, silk shot.
static func _weaver_web_shot(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.curl = -w * 0.9 - h * 0.3
	p.pitch = -w * 0.18
	p.body.y = w * 0.03
	p.pump = h * 0.12
	p.body.z = h * 0.04


## Widow: rears up high, forelegs spread, then a downward bite.
static func _widow_rear_bite(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.5 - h * 0.35
	p.body.y = w * 0.08 - h * 0.04
	p.raise_front = w * 1.0 - h * 0.5
	p.jaw = w * 1.2 - h * 0.4
	p.body.z = -h * 0.12


## Trapdoor: crouches flat, then an explosive lunge out of the crouch.
static func _trapdoor_ambush_lunge(w: float, _s: float, r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.08 + h * 0.03
	p.body.z = w * 0.06 - h * 0.25
	p.pitch = -w * 0.08 + h * 0.2
	p.jaw = w * 0.4 + h * 1.0 - (1.0 - r) * h * 0.4
	p.reach = h * 0.1


## Giant tarantula: both forelegs raised and slammed down, then a fang bite.
static func _tarantula_slam_bite(w: float, _s: float, r: float, h: float, p: AttackPose) -> void:
	p.raise_front = w * 1.0
	p.slam = h
	p.reach = h * 0.1
	p.pitch = w * 0.3 - h * 0.25
	p.body.y = w * 0.06 - h * 0.08
	p.body.z = -h * 0.08
	p.jaw = maxf(w * 1.0, h * 1.2) - (r if r > 0.0 else 0.0) * 1.2


## Matriarch: rises with forelegs spread wide behind the veil, fangs drive in.
static func _matriarch_veil_strike(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.45 - h * 0.3
	p.body.y = w * 0.1
	p.raise_front = 1.0 - h * 0.4
	p.reach = w * 0.08
	p.jaw = w * 1.3 - h * 0.3
	p.body.z = -h * 0.14
	p.roll = sin(w * PI) * 0.05


## Silk matriarch: two fast alternating foreleg lashes.
static func _matriarch_hybrid_lash(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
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
static func _matriarch_apex_crush(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.6 - h * 0.45
	p.body.y = w * 0.14 - h * 0.12
	p.raise_front = w * 1.0
	p.slam = h
	p.reach = h * 0.14
	p.jaw = w * 1.5 - h * 0.2
	p.body.z = -h * 0.16


# --- flyers and others ---

## Bee: abdomen curls under and the sting thrusts forward.
static func _bee_sting(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.curl = w * 1.0 + h * 0.5
	p.pitch = w * 0.2 - h * 0.35
	p.body.z = w * 0.06 - h * 0.2


## Bee fighter: a short dive with the sting leading.
static func _bee_fighter_dive_sting(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.curl = w * 1.2 + h * 0.4
	p.pitch = w * 0.3 - h * 0.5
	p.body.y = w * 0.08 - h * 0.12
	p.body.z = -h * 0.25


## Bee queen: hovers up, then a heavy downward sting.
static func _bee_queen_sting(w: float, s: float, _r: float, h: float, p: AttackPose) -> void:
	p.body.y = w * 0.12 - h * 0.1
	p.curl = w * 1.3 + h * 0.3
	p.pitch = -w * 0.1 - h * 0.25
	p.roll = sin(s * PI) * 0.1 if s > 0.0 else 0.0


# --- siege ---

## Bombardier: crouches and plants, the acid sac swells and the mortar tip
## rises; on firing the whole body kicks back and the sac empties.
static func _bombardier_mortar(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.04 + h * 0.03
	p.pitch = -w * 0.1 + h * 0.18
	p.curl = -w * 0.6 - h * 0.25
	p.pump = w * 0.3 - h * 0.35
	p.body.z = h * 0.12
	p.head_pitch = w * 0.1


## Catapult Beetle: braces low, the launch arm cocks back over the abdomen
## while the acid sac swells; on the shot the arm whips over, the sac
## empties and the body kicks back.
static func _catapult_lob(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.body.y = -w * 0.05 + h * 0.02
	p.pitch = -w * 0.06 + h * 0.12
	p.curl = w * 0.7 - h * 0.9
	p.pump = w * 0.4 - h * 0.45
	p.body.z = h * 0.14
	p.head_pitch = w * 0.15


## Silk slinger: rears back on its anchored hind legs, forelegs drawing the
## sling up and back; then whips everything forward and releases.
static func _slinger_sling(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.4 - h * 0.35
	p.body.z = w * 0.07 - h * 0.12
	p.body.y = w * 0.04
	p.raise_front = maxf(w, h * 0.6)
	p.reach = -w * 0.14 + h * 0.2
	p.slam = h * 0.4
	p.jaw = w * 0.5


## Leech: front end lifts and latches on with the sucker.
static func _leech_latch(w: float, _s: float, _r: float, h: float, p: AttackPose) -> void:
	p.pitch = w * 0.35 - h * 0.45
	p.head_pitch = -w * 0.4 + h * 0.5
	p.body.z = w * 0.05 - h * 0.22
	p.pump = h * 0.15
