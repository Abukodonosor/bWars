## Carrion Pit (centipede food drop-off, the "graveyard"): a sunken pit of
## mulch ringed by curved rib bones, littered with skulls, cracked shells
## and a rotting prey carcass; a sickly green glow rises and flies circle.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const C := preload("res://scripts/models/buildings/centipede_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const F := preload("res://scripts/models/buildings/food_kit.gd")

const ROT_GLOW := Color("7dff4a")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := C.root("CarrionPit", size)
	var b := r.body
	B.part(b, B.mesh("carrion_rim", func(): return Kit.lathe(PackedVector2Array([Vector2(1.95, 0), Vector2(1.7, 0.3),
			Vector2(1.3, 0.34), Vector2(1.0, 0.06), Vector2(0, 0.02)]), 24, 0.22, 7)), C.mulch(), Vector3.ZERO)
	F.surface(b, "carrion_ooze", 1.0, 0.05, B.glow(ROT_GLOW, 0.5))
	# Rib bones arching over the pit, every third one team-banded.
	for i in 7:
		var a := float(i) / 7.0 * TAU
		B.part(b, B.mesh("carrion_rib", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(-0.2, 0.5, 0),
				Vector3(-0.5, 0.75, 0), Vector3(-0.75, 0.7, 0)]), PackedFloat32Array([0.09, 0.07, 0.05, 0.02]), 7)),
				C.band(team) if i % 3 == 0 else C.bone(), Vector3(cos(a) * 1.55, 0.15, sin(a) * 1.55), Basis(Vector3.UP, -a))
	# Rotting carcass: a segmented grub-like body slumped across the pit.
	var carcass := B.part(b, B.mesh("carrion_carcass", func(): return Kit.ellipsoid(Vector3(0.3, 0.2, 0.75),
			func(t: float) -> float: return 0.75 + 0.25 * absf(sin(t * PI * 4.0)))), C.rot(), Vector3(0.15, 0.18, 0.1),
			Basis(Vector3.UP, 0.6) * Basis(Vector3.BACK, 0.25))
	r.add_motion(carcass, "pulse", 0.015, 0.7)
	# Bones, a skull-like head capsule and cracked shell halves on the mulch.
	for k in 6:
		var a := k * 1.15 + 0.4
		var at := Vector3(cos(a) * 1.15, 0.12, sin(a) * 1.15)
		F.item(b, "centipedes", at, 2.4 + (k % 3) * 0.6, a)
	for k in 3:
		var a := k * 2.2 + 1.2
		B.part(b, B.mesh("carrion_shell", func(): return Kit.ellipsoid(Vector3(0.28, 0.12, 0.36), Callable(), 0.6, 8, 12)),
				C.ring(), Vector3(cos(a) * 0.8, 0.08, sin(a) * 0.8), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.5))
	B.part(b, B.mesh("carrion_skull", func(): return Kit.ellipsoid(Vector3(0.22, 0.18, 0.26),
			func(t: float) -> float: return 0.7 + 0.3 * sin(t * PI))), C.bone(), Vector3(-0.7, 0.16, -0.5),
			Basis(Vector3.UP, 2.2))
	for k in 3:
		var puff := B.gem(r, b, Vector3(sin(k * 2.1) * 0.5, 0.35 + k * 0.2, cos(k * 2.1) * 0.5), 0.06, B.glow(ROT_GLOW, 1.4), k)
		r.add_motion(puff, "bob", 0.1, 0.6, k * 1.4)
	F.flies(r, b, Vector3(0.15, 0.75, 0.1), 6, 0.35, 11)
	F.flies(r, b, Vector3(-0.6, 0.55, -0.4), 4, 0.22, 23)
	B.light(b, ROT_GLOW, 0.9, 3.2, Vector3(0, 0.7, 0))
	return F.finish(r)
