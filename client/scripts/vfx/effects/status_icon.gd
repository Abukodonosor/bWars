## Crowd-control icon above a unit for the debuff's duration:
##   stun: three stars circling over the head (pale blue)
##   slow: a downward chevron bobbing (blue)
##   root: a spinning web knot overhead and a small web on the ground (silk)
## Shape comes from the table entry's "shape".
extends "res://scripts/vfx/vfx_effect.gd"

const STARS := 3

var _icons: Array[MeshInstance3D] = []
var _ground: MeshInstance3D
var _shape := "stun"


func _build() -> void:
	_shape = str(params.get("shape", "stun"))
	match _shape:
		"stun":
			for i in STARS:
				var s := Kit.billboard(Kit.Shape.STAR, Color.WHITE)
				s.scale = Vector3.ONE * 0.32
				add_child(s)
				_icons.append(s)
		"slow":
			var c := Kit.billboard(Kit.Shape.SLOW, Color.WHITE)
			c.scale = Vector3.ONE * 0.45
			add_child(c)
			_icons.append(c)
		_:
			var w := Kit.billboard(Kit.Shape.WEB, Color.WHITE)
			w.scale = Vector3.ONE * 0.5
			add_child(w)
			_icons.append(w)
			_ground = Kit.ground(Kit.Pattern.WEB, Color.WHITE, 0.9, 0.04)
			add_child(_ground)


func _start(_ctx: Dictionary) -> void:
	for i in _icons:
		Kit.set_color(i, color)
	if _ground != null:
		Kit.set_color(_ground, Color(color.r, color.g, color.b, 0.7))


func _update(_delta: float) -> void:
	var f := minf(age / 0.15, 1.0) * life_fade()
	match _shape:
		"stun":
			for i in _icons.size():
				var a := age * 4.0 + float(i) / _icons.size() * TAU
				_icons[i].position = Vector3(cos(a) * 0.35, 0.05 * sin(a * 2.0), sin(a) * 0.35)
				Kit.set_param(_icons[i], Kit.SPIN, age * 3.0)
				Kit.set_fade(_icons[i], f)
		"slow":
			_icons[0].position.y = -0.08 * fmod(age * 1.5, 1.0)
			Kit.set_fade(_icons[0], f * (0.7 + 0.3 * sin(age * 6.0)))
		_:
			Kit.set_param(_icons[0], Kit.SPIN, age * 1.5)
			Kit.set_fade(_icons[0], f)
			# Ground web sits at the feet: the node floats at icon height.
			_ground.position.y = -anchor_offset.y + Kit.GROUND_LIFT
			var r := radius if radius > 0.0 else 0.6
			_ground.scale = Vector3(r * 1.6, 1, r * 1.6)
			Kit.set_fade(_ground, f * 0.8)
