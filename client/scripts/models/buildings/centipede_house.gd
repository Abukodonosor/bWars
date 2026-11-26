## Symbiont Garden (supply, food trickle): a low bed of soft rotting wood
## overgrown with pale coral-like fungus and glowing mycelium threads, a few
## grubs half sunk in it; one team-banded chitin rib frames it.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("SymbiontGarden", size)
	var b := r.body
	var bed := B.mound(b, "cent_garden_bed", PackedVector2Array([Vector2(1.9, 0), Vector2(1.8, 0.3), Vector2(1.4, 0.5), Vector2(0, 0.55)]), C.rot(), 0.2, 17)
	bed.scale = Vector3(1.0, 1.0, 0.7)
	for at in [Vector3(-0.8, 0.45, 0.2), Vector3(0.4, 0.5, -0.3), Vector3(0.9, 0.4, 0.4), Vector3(-0.2, 0.5, 0.5)]:
		C.fungus_tuft(b, at, 6, 0.5, int(at.x * 10.0 + 20.0))
	C.mycelium(b, Vector3(-1.3, 0.35, 0.0), Vector3(0.0, 0.55, 0.1), 0.0)
	C.mycelium(b, Vector3(0.0, 0.55, 0.1), Vector3(1.3, 0.35, -0.2), 0.0)
	# Half-sunk grubs: pale fat bodies.
	var grub := B.mesh("cent_garden_grub", func(): return Kit.ellipsoid(Vector3(0.16, 0.13, 0.26), func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI * 6.0), 0.7, 10, 12))
	var grub_m := C.fungus(C.BIO)
	for g in [[Vector3(-0.3, 0.45, -0.4), 0.4], [Vector3(0.6, 0.42, 0.1), 2.1]]:
		var m := B.part(b, grub, grub_m, g[0], Basis(Vector3.UP, g[1]))
		r.add_motion(m, "pulse", 0.04, 1.1, g[1])
	C.arch(b, Vector3(0, 0, 0.1), 0.0, 1.5, 0.9, 0.14, 11, team, 2)
	B.light(b, C.BIO, 0.8, 3.0, Vector3(0, 1.0, 0))
	return r
