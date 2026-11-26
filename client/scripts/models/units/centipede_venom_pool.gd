## Venom Pool (Velvet Worm ground effect, r 1.8): a bubbling orange puddle
## with rising fumes.
## Static ground effect (unit-data id, not a creature): built by
## model_registry_extra.gd as a prop_anim.gd root with a Body, no scaffold.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")


static func build(_team: Color, size := 1.0) -> Node3D:
	var r := Prop.new()
	r.name = "VenomPool"
	r.scale = Vector3.ONE * size
	r.body = Node3D.new()
	r.body.name = "Body"
	r.add_child(r.body)
	var b := r.body
	B.part(b, B.mesh("cent_venom_pool", func(): return Kit.lathe(PackedVector2Array([Vector2(1.8, 0), Vector2(1.7, 0.03), Vector2(1.0, 0.05),
			Vector2(0, 0.06)]), 24, 0.3, 43)), B.glow(C.VENOM, 1.4), Vector3.ZERO)
	for k in 7:
		var a := k * 2.3
		var bub := B.part(b, B.mesh("cent_venom_bub", func(): return Kit.ellipsoid(Vector3(0.12, 0.08, 0.12))), B.sac(C.VENOM, Color(0.4, 0.1, 0.02), 1.0),
				Vector3(cos(a) * (0.3 + k * 0.17), 0.05, sin(a) * (0.3 + k * 0.17)))
		r.add_motion(bub, "pulse", 0.3, 2.2, k)
	for k in 3:
		var fume := B.part(b, B.mesh("cent_venom_fume", func(): return Kit.ellipsoid(Vector3(0.25, 0.18, 0.25))),
				B.Mat.glow(C.VENOM, 0.4, {"translucency": 1.0, "roughness": 1.0, "clearcoat": 0.0}), Vector3(sin(k * 2.0) * 0.6, 0.5 + k * 0.35, cos(k * 2.0) * 0.6))
		r.add_motion(fume, "bob", 0.2, 0.5, k * 2.0)
	return r
