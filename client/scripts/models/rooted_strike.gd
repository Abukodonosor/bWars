## Attack animation for rigless attackers (plant and fungus creeps): a child
## node with the rig's attack API (set_windup, strike, hit, attack_impact)
## that leans, squashes and snaps its parent model with the generic pose
## from attack_defaults_poses.gd. It sleeps (no _process) when idle.
extends Node3D

const Anims := preload("res://scripts/models/attack_anims.gd")

var anim := "gen_rooted_snap"
var _model: Node3D
var _rest := Transform3D.IDENTITY
var _windup := 0.0
var _t := -1.0
var _hit := 0.0
var _pose = Anims.AttackPose.new()


static func attach(model: Node3D, anim_id: String) -> Node3D:
	var n: Node3D = load("res://scripts/models/rooted_strike.gd").new()
	n.name = "RootedStrike"
	n.anim = anim_id
	n._model = model
	n._rest = model.transform
	model.add_child(n)
	n.set_process(false)
	return n


func set_windup(amount: float, _kind := "", _duration := 0.0) -> void:
	_windup = clampf(amount, 0.0, 1.0)
	set_process(true)


func strike(_kind := "") -> void:
	_windup = 0.0
	_t = 0.0
	set_process(true)


func play_attack(kind := "", phase := "strike") -> void:
	if phase == "windup":
		set_windup(1.0, kind)
	elif phase == "cancel":
		set_windup(0.0)
	else:
		strike(kind)


func hit(_from := Vector3.ZERO, strength := 1.0) -> void:
	_hit = clampf(strength, 0.3, 1.0)
	set_process(true)


func attack_impact() -> float:
	return float(Anims.timing(anim).impact)


func _process(delta: float) -> void:
	if _model == null:
		return
	var tm := Anims.timing(anim)
	var s := 0.0
	var r := 0.0
	if _t >= 0.0:
		_t += delta
		if _t < tm.strike:
			s = _t / tm.strike
		elif _t < tm.strike + tm.recover:
			s = 1.0
			r = (_t - tm.strike) / tm.recover
		else:
			_t = -1.0
	_hit = maxf(_hit - delta * 4.0, 0.0)
	Anims.pose(anim, _windup, s, r, _pose)
	var squash: float = 1.0 + _pose.pump * 0.3 - _hit * 0.08
	var b := Basis(Vector3.RIGHT, _pose.pitch * 0.4).scaled(Vector3(squash, 2.0 - squash, squash))
	_model.transform = _rest * Transform3D(b, _pose.body * 0.3)
	if _t < 0.0 and _windup <= 0.0 and _hit <= 0.0:
		_model.transform = _rest
		set_process(false)
