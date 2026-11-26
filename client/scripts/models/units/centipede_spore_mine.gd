## Spore Mine (Velvet Worm trap): a small half-buried puffball with gold
## specks, barely visible (hidden until stepped on).
## Static ground effect (unit-data id, not a creature): built by
## model_registry_extra.gd as a prop_anim.gd root with a Body, no scaffold.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")


static func build(_team: Color, size := 1.0) -> Node3D:
	var r := Prop.new()
	r.name = "SporeMine"
	r.scale = Vector3.ONE * size
	r.body = Node3D.new()
	r.body.name = "Body"
	r.add_child(r.body)
	var b := r.body
	B.part(b, B.mesh("cent_mine_soil", func(): return Kit.lathe(PackedVector2Array([Vector2(0.45, 0), Vector2(0.35, 0.06), Vector2(0, 0.08)]), 12, 0.3, 45)),
			B.soil(true), Vector3.ZERO)
	var ball := B.part(b, B.mesh("cent_mine_ball", func(): return Kit.ellipsoid(Vector3(0.22, 0.14, 0.22), Callable(), 0.6, 8, 10)),
			C.fungus(C.SPORE), Vector3(0, 0.05, 0))
	r.add_motion(ball, "pulse", 0.05, 0.8)
	for k in 5:
		var a := k * 1.25
		B.part(b, B.mesh("cent_mine_speck", func(): return Kit.ellipsoid(Vector3.ONE * 0.025)), B.glow(C.SPORE, 1.5),
				Vector3(cos(a) * 0.15, 0.14 + (k % 2) * 0.02, sin(a) * 0.15))
	return r
