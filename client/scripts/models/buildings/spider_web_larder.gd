## Web Larder (spider food store): a low basalt ring with four short bone
## posts; silk lines sag between them and silk-wrapped prey cocoons hang
## from the lines, swaying. Low and wide: no post is taller than a spider.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const F := preload("res://scripts/models/buildings/food_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("WebLarder", size, "spiders")
	var b := r.body
	F.basin(b, "larder", 1.85, 0.26, B.stone(), 17)
	F.surface(b, "larder_floor", 1.4, 0.06, B.silk())
	var tops: Array[Vector3] = []
	for i in 4:
		var a := float(i) / 4.0 * TAU + PI * 0.25
		var at := Vector3(cos(a) * 1.5, 0.15, sin(a) * 1.5)
		B.horn(b, at, -a + PI, 0.95, 0.09, B.bone() if i % 2 == 0 else B.team_silk(team), 0.6)
		tops.append(at + Vector3(-cos(a) * 0.2, 0.85, -sin(a) * 0.2))
	for i in 4:
		B.strand(b, tops[i], tops[(i + 1) % 4], 0.22)
	B.strand(b, tops[0], tops[2], 0.3)
	# Wrapped prey hanging from the lines: each cocoon on its own node so it sways.
	var wrap := B.Mat.matte(Color(0.9, 0.88, 0.82), {"translucency": 0.6, "roughness": 0.6, "mottling": 0.3})
	for i in 5:
		var t := float(i) / 5.0
		var a: Vector3 = tops[i % 4]
		var c: Vector3 = tops[(i + 1) % 4]
		var top := a.lerp(c, 0.35 + t * 0.4) - Vector3(0, 0.16, 0)
		var hang := Node3D.new()
		hang.position = top
		b.add_child(hang)
		B.cocoon(hang, Vector3(0, -0.42, 0), 0.11 + (i % 2) * 0.03, 0.2 + (i % 3) * 0.05, wrap, Vector3.ZERO)
		r.add_motion(hang, "sway", 0.12, 0.9 + i * 0.17, i * 1.3)
	# Two wrapped bundles stored on the floor.
	for i in 2:
		var a := 1.2 + i * 2.6
		F.item(b, "spiders", Vector3(cos(a) * 0.6, 0.12, sin(a) * 0.6), 3.0, a)
	B.light(b, Color("b49bff"), 0.5, 3.0, Vector3(0, 0.9, 0))
	return F.finish(r)
