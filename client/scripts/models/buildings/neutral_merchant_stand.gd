## Beetle Merchant (neutral_merchant_stand; the neutral item shop,
## docs/ITEMS.md). Brief: a dung beetle beside a two-wheeled cart heaped with
## trinkets under a leaf awning, a firefly jar on a pole. No team colour.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(_team: Color, size := 1.0) -> Node3D:
	var r := B.root("BeetleMerchant", size, "neutral")
	var b := r.body
	var wood := B.wood()
	# Cart bed and two wheels.
	B.part(b, B.mesh("merchant_bed", func(): return Kit.ellipsoid(Vector3(0.9, 0.18, 0.55), Callable(), 0.7, 10, 8)), wood,
		Vector3(0.3, 0.55, 0))
	for z in [-0.6, 0.6]:
		B.part(b, B.mesh("merchant_wheel", func(): return B._ring_xz(0.36, 0.06)), wood, Vector3(0.3, 0.45, z),
			Basis(Vector3.RIGHT, PI * 0.5))
	# The heap of goods: amber, jars, scrolls.
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var goods: Array[Material] = [B.resin(0.6), B.sac(Color(0.5, 1.0, 0.4), Color(0.3, 0.6, 0.2), 0.6), B.silk()]
	for i in 7:
		B.part(b, B.mesh("merchant_good_%d" % (i % 3), func(): return Kit.ellipsoid(Vector3(0.16, 0.13, 0.16), Callable(), 0.7, 6, 8)),
			goods[i % 3], Vector3(0.3 + rng.randf_range(-0.6, 0.6), 0.78 + rng.randf() * 0.15, rng.randf_range(-0.35, 0.35)))
	# Leaf awning on two poles.
	B.part(b, B.mesh("merchant_awning", func(): return Kit.ellipsoid(Vector3(1.0, 0.05, 0.6), Callable(), 0.8, 10, 8)),
		B.Mat.matte(Color(0.35, 0.55, 0.2)), Vector3(0.3, 1.55, -0.1))
	for x in [-0.5, 1.1]:
		B.part(b, B.mesh("merchant_pole", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.8, 0),
			Vector3(0, 1.55, 0)]), PackedFloat32Array([0.045, 0.04, 0.03]), 6)), wood, Vector3(x, 0.0, -0.5))
	# The merchant: a round dark beetle resting beside the cart.
	B.part(b, B.mesh("merchant_beetle", func(): return Kit.ellipsoid(Vector3(0.45, 0.32, 0.55), Callable(), 0.6, 10, 12)),
		B.Mat.matte(B.CHITIN.darkened(0.2), {"clearcoat": 0.8}), Vector3(-0.9, 0.35, 0.2))
	B.gem(r, b, Vector3(1.1, 1.7, -0.5), 0.12, B.glow(Color(0.85, 1.0, 0.35), 2.2))
	B.light(b, Color(0.85, 1.0, 0.35), 0.7, 3.0, Vector3(1.1, 1.7, -0.5))
	return r
