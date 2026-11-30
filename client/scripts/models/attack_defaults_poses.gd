## Generic attack poses for attack_defaults.gd, same contract as the hand-
## made ones in attack_anims.gd: `w` windup 0..1, `s` strike and `r`
## recovery progress, `h` the strike envelope (peaks on the damage frame).
## Shooting poses share one rhythm: an aim turn early in the windup (the
## head sweeps onto the target and settles), a draw back, the release on
## the damage frame, and a recoil that eases out over the recovery.
extends RefCounted

## id -> {strike, recover, impact}. Strike and recovery are replaced per
## unit from its data windup and cooldown (attack_defaults.timing_for).
const ANIMS := {
	"gen_bite_lunge": {"strike": 0.2, "recover": 0.32, "impact": 1.0},
	"gen_claw_lunge": {"strike": 0.2, "recover": 0.34, "impact": 1.0},
	"gen_sting_thrust": {"strike": 0.18, "recover": 0.34, "impact": 1.1},
	"gen_slam_rear": {"strike": 0.3, "recover": 0.5, "impact": 1.6},
	"gen_flyer_dive": {"strike": 0.22, "recover": 0.4, "impact": 1.0},
	"gen_worker_bite": {"strike": 0.14, "recover": 0.22, "impact": 0.5},
	"gen_worm_lunge": {"strike": 0.24, "recover": 0.4, "impact": 0.9},
	"gen_healer_pulse": {"strike": 0.3, "recover": 0.4, "impact": 0.0},
	"gen_kamikaze_burst": {"strike": 0.3, "recover": 0.2, "impact": 1.8},
	"gen_rooted_snap": {"strike": 0.18, "recover": 0.4, "impact": 1.0},
	"gen_rooted_spit": {"strike": 0.2, "recover": 0.45, "impact": 0.7},
	"gen_spit_shot": {"strike": 0.2, "recover": 0.4, "impact": 0.8},
	"gen_flyer_spit": {"strike": 0.2, "recover": 0.36, "impact": 0.7},
	"gen_dart_shot": {"strike": 0.16, "recover": 0.36, "impact": 0.9},
	"gen_spine_volley": {"strike": 0.28, "recover": 0.5, "impact": 0.7},
	"gen_sling_shot": {"strike": 0.24, "recover": 0.8, "impact": 0.6},
	"gen_mortar_arc": {"strike": 0.22, "recover": 0.9, "impact": 0.6},
	"gen_beam": {"strike": 0.4, "recover": 0.4, "impact": 0.5},
}


## Head sweep onto the target in the first part of the windup.
static func _aim(w: float) -> float:
	return sin(clampf(w / 0.45, 0.0, 1.0) * PI) * 0.18


## Kick back after the shot, easing out over the recovery.
static func _recoil(s: float, r: float) -> float:
	if r > 0.0:
		return pow(1.0 - r, 1.5)
	return smoothstep(0.0, 0.35, s) if s > 0.0 else 0.0


# --- melee ---

## Bite lunge: head pulls up and jaws gape, then the whole body drives in.
static func _gen_bite_lunge(w: float, _s: float, _r: float, h: float, p) -> void:
	p.body.z = w * 0.06 - h * 0.15
	p.pitch = w * 0.12 - h * 0.1
	p.head_pitch = -w * 0.3 + h * 0.35
	p.jaw = w * 1.1 - h * 0.4


## Claw lunge (spiders, centipedes): forelegs cock high, then rake down
## while the body lunges and the fangs close.
static func _gen_claw_lunge(w: float, _s: float, _r: float, h: float, p) -> void:
	p.raise_front = w * 0.9
	p.slam = h * 0.8
	p.reach = h * 0.12
	p.pitch = w * 0.2 - h * 0.15
	p.body.z = w * 0.05 - h * 0.14
	p.jaw = w * 0.9 - h * 0.3


## Sting: abdomen curls under the body and thrusts forward.
static func _gen_sting_thrust(w: float, _s: float, _r: float, h: float, p) -> void:
	p.curl = w * 1.2 + h * 0.6
	p.pitch = -w * 0.1 + h * 0.12
	p.body.y = w * 0.04 - h * 0.03
	p.body.z = w * 0.05 - h * 0.14


## Slam: rears up on the hind legs, then crashes the front end down.
static func _gen_slam_rear(w: float, _s: float, _r: float, h: float, p) -> void:
	p.pitch = w * 0.5 - h * 0.35
	p.body.y = w * 0.1 - h * 0.08
	p.raise_front = w
	p.slam = h
	p.reach = h * 0.1
	p.head_pitch = -w * 0.3 + h * 0.6
	p.jaw = w * 1.2 - h * 0.3


## Flyer dive: climbs and tips nose-down, swoops through the target, pulls up.
static func _gen_flyer_dive(w: float, s: float, _r: float, h: float, p) -> void:
	p.body.y = w * 0.12 - h * 0.16
	p.pitch = w * 0.25 - h * 0.5
	p.body.z = w * 0.04 - h * 0.25
	p.curl = h * 0.6
	p.roll = sin(s * PI) * 0.1 if s > 0.0 else 0.0


## Worker: a small, quick bite.
static func _gen_worker_bite(w: float, _s: float, _r: float, h: float, p) -> void:
	p.body.z = w * 0.03 - h * 0.06
	p.head_pitch = -w * 0.18 + h * 0.22
	p.jaw = w * 0.8 - h * 0.25


## Worms and leeches: the front end rears into an S, then strikes forward.
static func _gen_worm_lunge(w: float, _s: float, _r: float, h: float, p) -> void:
	p.pitch = w * 0.4 - h * 0.4
	p.head_pitch = -w * 0.35 + h * 0.45
	p.body.z = w * 0.06 - h * 0.2
	p.jaw = w * 0.8
	p.pump = h * 0.1


## Healer: a soft rise and a slow sac pulse, no lunge.
static func _gen_healer_pulse(w: float, s: float, _r: float, _h: float, p) -> void:
	var pulse := sin(s * PI) if s > 0.0 else 0.0
	p.body.y = w * 0.03
	p.pitch = w * 0.08
	p.pump = w * 0.15 + pulse * 0.2
	p.raise_front = w * 0.3
	p.head_pitch = -w * 0.15


## Kamikaze: swells and shudders through the windup, bursts on the frame.
static func _gen_kamikaze_burst(w: float, _s: float, _r: float, h: float, p) -> void:
	var shake := sin(w * PI * 9.0) * w * 0.06
	p.pump = w * 0.6 + h * 0.6
	p.roll = shake
	p.yaw = shake * 0.5
	p.body.y = -w * 0.04 + h * 0.05
	p.body.z = -h * 0.1


## Plants and fungi (rooted creeps, see rooted_strike.gd): lean back, snap.
static func _gen_rooted_snap(w: float, _s: float, _r: float, h: float, p) -> void:
	p.pitch = w * 0.25 - h * 0.35
	p.body.z = w * 0.04 - h * 0.08
	p.jaw = w * 1.0 - h * 0.6


static func _gen_rooted_spit(w: float, s: float, r: float, h: float, p) -> void:
	p.pitch = w * 0.2 - h * 0.1 + _recoil(s, r) * 0.1
	p.pump = w * 0.3 - h * 0.25


# --- shooting ---

## Spit: aim, rear back with the sac swelling, spit, recoil.
static func _gen_spit_shot(w: float, s: float, r: float, h: float, p) -> void:
	var k := _recoil(s, r)
	p.head_yaw = _aim(w)
	p.pitch = w * 0.25 - h * 0.12
	p.body.z = w * 0.06 + k * 0.05
	p.body.y = w * 0.03
	p.pump = w * 0.3 - h * 0.25
	p.head_pitch = -w * 0.25 + h * 0.2
	p.jaw = w * 0.6 + h * 0.4


## Flyer spit: hover up and back, nose tips onto the target, a spit and
## a backward bob.
static func _gen_flyer_spit(w: float, s: float, r: float, h: float, p) -> void:
	var k := _recoil(s, r)
	p.head_yaw = _aim(w)
	p.body.y = w * 0.06
	p.pitch = -w * 0.18 + k * 0.12
	p.body.z = w * 0.05 + k * 0.08
	p.pump = w * 0.2 - h * 0.2


## Dart or sting shot: abdomen curls forward under the body, held, thrust.
static func _gen_dart_shot(w: float, s: float, r: float, h: float, p) -> void:
	var k := _recoil(s, r)
	p.head_yaw = _aim(w) * 0.6
	p.curl = w * 1.4 + h * 0.4 - k * 0.3
	p.pitch = -w * 0.15 + k * 0.08
	p.body.y = w * 0.05
	p.body.z = w * 0.04 + k * 0.06


## Spine volley: crouch, hunch the back to raise the launcher spines, a
## shuddering release of several spines, then settle.
static func _gen_spine_volley(w: float, s: float, r: float, h: float, p) -> void:
	var shudder := absf(sin(s * PI * 3.0)) if s > 0.0 and r <= 0.0 else 0.0
	p.head_yaw = _aim(w) * 0.5
	p.body.y = -w * 0.05 + shudder * 0.03
	p.pitch = -w * 0.12 + shudder * 0.05
	p.curl = -w * 0.5
	p.pump = w * 0.25 - h * 0.15
	p.body.z = _recoil(s, r) * 0.05


## Sling: rear back drawing the forelegs up, whip forward, release.
static func _gen_sling_shot(w: float, s: float, r: float, h: float, p) -> void:
	p.head_yaw = _aim(w) * 0.5
	p.pitch = w * 0.35 - h * 0.3
	p.body.z = w * 0.07 - h * 0.1 + _recoil(s, r) * 0.03
	p.raise_front = maxf(w, h * 0.5)
	p.reach = -w * 0.12 + h * 0.18
	p.slam = h * 0.3


## Mortar: plant low, sac swells and the tip rises, the body kicks back.
static func _gen_mortar_arc(w: float, s: float, r: float, h: float, p) -> void:
	var k := _recoil(s, r)
	p.body.y = -w * 0.05 + k * 0.03
	p.pitch = -w * 0.1 + k * 0.16
	p.curl = -w * 0.6 - h * 0.2
	p.pump = w * 0.35 - h * 0.4
	p.body.z = k * 0.12


## Beam: braced and still, jaws wide, a held tremble while it fires.
static func _gen_beam(w: float, s: float, r: float, _h: float, p) -> void:
	var hum := sin(s * PI * 14.0) * 0.015 if s > 0.0 and r <= 0.0 else 0.0
	p.head_yaw = _aim(w)
	p.body.y = -w * 0.03
	p.body.z = w * 0.03 + hum + _recoil(s, r) * 0.02
	p.head_pitch = -w * 0.2
	p.jaw = w * 1.2
	p.pump = w * 0.2
