## Royal Altar (utility: trains and revives the Queen hero).
## Brief: a raised terrace of honeycomb wax tiles with a carved resin crown
## on a pedestal at the centre, gold-amber glow; ceremonial and symmetrical,
## the only ant building with straight terraces.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("RoyalAltar", size, "ants")
	var b := r.body
	var gold: Color = B.GLOW.royal
	var wax := B.wax()
	# Three square terraces of wax tiles (straight edges, rotated 45 degrees).
	for k in 3:
		var w := 1.85 - k * 0.5
		B.part(b, B.mesh("altar_step_%d" % k, func(): return Kit.lathe(PackedVector2Array([Vector2(w, 0), Vector2(w, 0.32),
				Vector2(w * 0.96, 0.36), Vector2(0.0, 0.36)]), 4, 0.0, k)), wax, Vector3(0, k * 0.36, 0), Basis(Vector3.UP, PI * 0.25))
		B.comb(b, Vector3(0, k * 0.36 + 0.33, 0), 2 - mini(k, 1), 0.3, 0.04, wax)
	# Pedestal and the resin crown.
	B.part(b, B.mesh("altar_pedestal", func(): return Kit.lathe(PackedVector2Array([Vector2(0.35, 0), Vector2(0.25, 0.4),
			Vector2(0.32, 0.5), Vector2(0.0, 0.5)]), 8, 0.0, 1)), B.soil(true), Vector3(0, 1.08, 0))
	var crown := Node3D.new()
	crown.position = Vector3(0, 1.62, 0)
	b.add_child(crown)
	B.part(crown, B.mesh("altar_crown_ring", func(): return B._ring_xz(0.3, 0.06)), B.resin(0.9), Vector3.ZERO)
	for i in 7:
		var a := float(i) / 7 * TAU
		B.part(crown, B.mesh("altar_crown_spike", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.22, 0), Vector3(0, 0.36, 0.02)]),
				PackedFloat32Array([0.05, 0.03, 0.004]), 6)), B.glow(gold, 1.8), Vector3(cos(a) * 0.3, 0, sin(a) * 0.3))
	r.add_motion(crown, "spin", 0.0, 0.4)
	B.light(b, gold, 1.2, 3.5, Vector3(0, 2.2, 0))
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		B.banner(r, b, Vector3(cos(a) * 1.55, 0.36, sin(a) * 1.55), team, 1.0)
	return r
