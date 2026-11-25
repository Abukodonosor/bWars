## Web strand: a thin silk line from the shooter to the flying knot. After the
## hit the strand hangs there briefly and fades (sags a little).
extends "res://scripts/vfx/vfx_trail.gd"

const THICKNESS := 0.035

var _strand: MeshInstance3D
var _knot: MeshInstance3D


func _build() -> void:
	_strand = Kit.beam(1.0, 1.0, 1.0, Color.WHITE)
	_strand.set_as_top_level(true)
	Kit.set_param(_strand, &"streaks", 2.0)
	Kit.set_param(_strand, &"taper", 0.0)
	add_child(_strand)
	_knot = Kit.billboard(Kit.Shape.WEB, Color.WHITE)
	_knot.scale = Vector3.ONE * 0.45
	add_child(_knot)


func _begin(_ctx: Dictionary) -> void:
	Kit.set_color(_strand, color)
	Kit.set_color(_knot, color)
	Kit.set_fade(_strand, 0.9)
	Kit.set_fade(_knot, 1.0)
	_knot.visible = true
	_strand.visible = true
	_place_strand(origin, position, 0.0)


func _on_land() -> void:
	_knot.visible = false


func _tick_trail(_delta: float) -> void:
	var sag := 0.0
	if landed:
		sag = (1.0 - life_fade()) * 0.4
		Kit.set_fade(_strand, 0.9 * life_fade())
	_place_strand(origin, position, sag)
	Kit.set_param(_knot, Kit.SPIN, age * 6.0)


## Stretches the unit cylinder (axis Y, centred) between a and b.
func _place_strand(a: Vector3, b: Vector3, sag: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.01:
		_strand.visible = false
		return
	_strand.visible = true
	var y := d / length
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y)
	var mid := (a + b) * 0.5 - Vector3(0, sag, 0)
	_strand.global_transform = Transform3D(Basis(x * THICKNESS, y * length, z * THICKNESS), mid)
