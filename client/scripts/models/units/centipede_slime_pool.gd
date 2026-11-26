## Slime Pool (Velvet Worm ground effect, r 2): a glossy white slime puddle
## with sticky strands and bubbles, faint green sheen.
## Static ground effect (unit-data id, not a creature): built by
## model_registry_extra.gd as a prop_anim.gd root with a Body, no scaffold.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")


static func build(_team: Color, size := 1.0) -> Node3D:
	var r := Prop.new()
	r.name = "SlimePool"
	r.scale = Vector3.ONE * size
	r.body = Node3D.new()
	r.body.name = "Body"
	r.add_child(r.body)
	var b := r.body
	B.part(b, B.mesh("cent_slime_pool", func(): return Kit.lathe(PackedVector2Array([Vector2(2.0, 0), Vector2(1.9, 0.03), Vector2(1.2, 0.06),
			Vector2(0, 0.07)]), 24, 0.25, 41)), C.slime(), Vector3.ZERO)
	for k in 6:
		var a := k * 1.9
		var bub := B.part(b, B.mesh("cent_slime_bub", func(): return Kit.ellipsoid(Vector3(0.1, 0.07, 0.1))), C.slime(),
				Vector3(cos(a) * (0.4 + k * 0.2), 0.06, sin(a) * (0.4 + k * 0.2)))
		r.add_motion(bub, "pulse", 0.15, 1.5, k)
	for k in 3:
		var a := k * 2.1 + 0.5
		B.strand(b, Vector3(cos(a) * 0.5, 0.06, sin(a) * 0.5), Vector3(cos(a) * 1.4, 0.06, sin(a) * 1.4), -0.1, 0.02)
	return r
