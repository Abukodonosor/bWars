## Slime Grotto (mutation: House Centipede, Velvet Worm): a wet rock grotto
## curtained with hanging strands of glistening slime, moss on top, a
## green-cyan glow behind the curtain; team-banded rib over the mouth.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("SlimeGrotto", size)
	var b := r.body
	var rock := B.mound(b, "cent_grotto_rock", PackedVector2Array([Vector2(1.9, 0), Vector2(1.85, 0.7), Vector2(1.5, 1.4), Vector2(0.8, 1.75),
			Vector2(0, 1.8)]), B.basalt(), 0.35, 27)
	rock.scale = Vector3(1.0, 1.0, 0.8)
	B.part(b, B.mesh("cent_grotto_moss", func(): return Kit.lathe(PackedVector2Array([Vector2(1.2, 1.45), Vector2(0.9, 1.75), Vector2(0, 1.9)]), 18, 0.3, 4)),
			B.Mat.matte(Color(0.2, 0.32, 0.12), {"mottling": 0.5, "mottle_scale": 14.0}), Vector3.ZERO, Basis.from_scale(Vector3(1, 1, 0.8)))
	B.entrance(b, Vector3(0, 0, -1.4), 0.0, 0.75, 1.0, null, B.basalt())
	B.gem(r, b, Vector3(0, 0.5, -1.2), 0.25, B.glow(C.BIO, 1.8))
	var sl := C.slime()
	for k in 9:
		var x := lerpf(-0.65, 0.65, k / 8.0)
		var top := 1.0 * sqrt(maxf(1.0 - pow(x / 0.75, 2.0), 0.0))
		var drop := top * (0.5 + 0.4 * sin(k * 2.7) * sin(k * 2.7))
		var strand := B.part(b, B.mesh("cent_grotto_slime_%d" % k, func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, -drop * 0.6, 0),
				Vector3(0, -drop, 0)]), PackedFloat32Array([0.035, 0.025, 0.045]), 5)), sl, Vector3(x, top, -1.45))
		r.add_motion(strand, "sway", 0.05, 0.8, k)
	C.arch(b, Vector3(0, 0, -1.5), 0.0, 0.95, 1.25, 0.12, 9, team, 2)
	B.light(b, C.BIO, 1.0, 3.0, Vector3(0, 0.6, -1.0))
	return r
