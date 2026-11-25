## Work animations: looping gestures for workers at a job, one function per
## kind and faction style. The rig plays them while play_work(kind) is set
## and the unit stands still (walking fades them out). Each writes offsets
## into an AttackPose (attack_anims.gd), so the same rig plumbing poses the
## body, head, jaws, abdomen and front legs.
##
## Kinds: gather_minerals, gather_food, build, repair, drop (one-shot hop).
## Styles: ant (mandibles and front legs), spider (silk, wrapping), bee.
## STROKES say how many particle strokes a cycle has and which effect they
## throw (chips, juice, dust, silk, resin); the rig emits them in phase.
extends RefCounted

const Anims := preload("res://scripts/models/attack_anims.gd")

## kind -> {period: seconds per cycle, strokes: particle hits per cycle, fx}
const WORK := {
	"gather_minerals": {"period": 0.9, "strokes": 2, "fx": "chips"},
	"gather_food": {"period": 1.1, "strokes": 1, "fx": "juice"},
	"build": {"period": 0.8, "strokes": 2, "fx": "dust"},
	"repair": {"period": 1.0, "strokes": 1, "fx": "resin"},
	"drop": {"period": 0.35, "strokes": 0, "fx": ""},
}
## Faction styles that have their own gestures (fx overrides per style).
const STYLE_FX := {"spider": {"gather_minerals": "silk", "gather_food": "silk", "build": "silk"}}

static var _script: GDScript
static var _funcs: Dictionary = {}


static func has(kind: String) -> bool:
	return WORK.has(kind)


static func period(kind: String) -> float:
	return float(WORK.get(kind, WORK["build"]).period)


static func strokes(kind: String) -> int:
	return int(WORK.get(kind, {}).get("strokes", 0))


static func fx(kind: String, style: String) -> String:
	var over: Dictionary = STYLE_FX.get(style, {})
	return str(over.get(kind, WORK.get(kind, {}).get("fx", "")))


## Whether `style` has a gesture for `kind` (tests: every worker can work).
static func registered(kind: String, style: String) -> bool:
	return _has("_%s_%s" % [style, kind]) or _has("_any_%s" % kind)


## Fills `p` for `kind` at cycle phase `ph` (0..1), scaled by weight `k`.
static func pose(kind: String, style: String, ph: float, k: float, p: Anims.AttackPose) -> void:
	p.clear()
	if k <= 0.0:
		return
	var f := "_%s_%s" % [style, kind]
	if not _has(f):
		f = "_any_%s" % kind
	if _has(f):
		_self().call(f, ph, p)
	p.body *= k
	p.pitch *= k
	p.roll *= k
	p.yaw *= k
	p.head_pitch *= k
	p.head_yaw *= k
	p.jaw *= k
	p.curl *= k
	p.pump *= k
	p.raise_front *= k
	p.reach *= k
	p.slam *= k


static func _self() -> GDScript:
	if _script == null:
		_script = load("res://scripts/models/work_anims.gd")
		for m in _script.get_script_method_list():
			_funcs[m.name] = true
	return _script


static func _has(f: String) -> bool:
	_self()
	return _funcs.has(f)


## Two alternating beats per cycle (left, right): 0..1 pulse for each.
static func _beat(ph: float, offset: float) -> float:
	return pow(maxf(sin((ph + offset) * TAU), 0.0), 2.0)


# --- ants ---

## Chipping a crystal: head chops down with the mandibles while the front
## legs scrape alternately; the body rocks into each blow.
static func _ant_gather_minerals(ph: float, p: Anims.AttackPose) -> void:
	var l := _beat(ph, 0.0)
	var r := _beat(ph, 0.5)
	p.head_pitch = 0.25 + (l + r) * 0.3
	p.jaw = 0.6 - (l + r) * 0.5
	p.raise_front = maxf(l, r) * 0.6
	p.leg_side = 1.0 if l > r else -1.0
	p.slam = maxf(l, r) * 0.4
	p.reach = 0.05
	p.body.z = -(l + r) * 0.03
	p.pitch = -0.08


## Eating: bites off a piece then chews it, quick jaw work, head bobbing.
static func _ant_gather_food(ph: float, p: Anims.AttackPose) -> void:
	var bite := _beat(ph, 0.0)
	p.head_pitch = 0.2 + bite * 0.35
	p.jaw = 0.3 + absf(sin(ph * TAU * 4.0)) * 0.5
	p.body.z = -bite * 0.04
	p.head_yaw = sin(ph * TAU) * 0.08


## Building: packs soil with alternating front-leg hammer blows, head nods.
static func _ant_build(ph: float, p: Anims.AttackPose) -> void:
	var l := _beat(ph, 0.0)
	var r := _beat(ph, 0.5)
	p.raise_front = maxf(l, r) * 0.9
	p.leg_side = 1.0 if l > r else -1.0
	p.slam = maxf(l, r) * 0.8
	p.reach = 0.08
	p.head_pitch = 0.15 + (l + r) * 0.15
	p.body.y = -(l + r) * 0.02
	p.pitch = -0.05


## Repair: spits resin onto the damage and pats it smooth.
static func _any_repair(ph: float, p: Anims.AttackPose) -> void:
	var spit := _beat(ph, 0.0)
	var pat := _beat(ph, 0.5)
	p.head_pitch = 0.1 + spit * 0.3
	p.jaw = spit * 0.9
	p.body.z = -spit * 0.05
	p.raise_front = pat * 0.6
	p.slam = pat * 0.5


## Drop-off: a small hop as the load is set down.
static func _any_drop(ph: float, p: Anims.AttackPose) -> void:
	p.body.y = sin(ph * PI) * 0.06
	p.head_pitch = 0.3 * sin(ph * PI)
	p.jaw = 0.8 * sin(ph * PI)


# --- spiders ---

## Spider at a crystal: cuts silk strands with the fangs and pulls them with
## the front legs (alternating), abdomen dabbing anchor lines down.
static func _spider_gather_minerals(ph: float, p: Anims.AttackPose) -> void:
	var l := _beat(ph, 0.0)
	var r := _beat(ph, 0.5)
	p.raise_front = 0.3 + maxf(l, r) * 0.5
	p.leg_side = 1.0 if l > r else -1.0
	p.reach = maxf(l, r) * 0.1
	p.jaw = (l + r) * 0.7
	p.curl = -0.2 - absf(sin(ph * TAU * 2.0)) * 0.3
	p.pitch = 0.05


## Wrapping prey: the body turns the bundle round while the hind end lays
## silk (abdomen dabs), forelegs rotating it.
static func _spider_gather_food(ph: float, p: Anims.AttackPose) -> void:
	p.yaw = sin(ph * TAU) * 0.18
	p.roll = sin(ph * TAU) * 0.05
	p.curl = 0.4 + sin(ph * TAU * 2.0) * 0.35
	p.raise_front = 0.5 + sin(ph * TAU) * 0.2
	p.leg_side = signf(sin(ph * TAU))
	p.reach = 0.06
	p.jaw = 0.4


## Spinning silk onto a construction: the body sways side to side, the
## abdomen sweeps lines down, front legs guide them.
static func _spider_build(ph: float, p: Anims.AttackPose) -> void:
	p.yaw = sin(ph * TAU) * 0.22
	p.body.x = sin(ph * TAU) * 0.04
	p.curl = 0.3 + absf(sin(ph * TAU)) * 0.5
	p.pump = absf(sin(ph * TAU * 2.0)) * 0.06
	p.raise_front = 0.35
	p.reach = 0.05


# --- bees ---

static func _bee_gather_food(ph: float, p: Anims.AttackPose) -> void:
	p.pitch = -0.2 - _beat(ph, 0.0) * 0.2
	p.head_pitch = 0.3
	p.curl = sin(ph * TAU) * 0.2


static func _bee_gather_minerals(ph: float, p: Anims.AttackPose) -> void:
	p.pitch = -0.25
	p.head_pitch = 0.35 + _beat(ph, 0.0) * 0.2
	p.jaw = _beat(ph, 0.0) * 0.8


static func _bee_build(ph: float, p: Anims.AttackPose) -> void:
	# Wax work: abdomen pumps wax flakes, legs knead.
	p.pump = _beat(ph, 0.0) * 0.12
	p.curl = 0.3 + _beat(ph, 0.5) * 0.3
	p.head_pitch = 0.25
