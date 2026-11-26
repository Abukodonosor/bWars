## Tunnel Network (yellow ants' tier-2 mutation, Worker -> Runner, and a fast
## tunnel hub). Brief: a broad ring-mound hub with three tunnel arches
## radiating outward, each sealed with yellow wax rings, sulphur glow from
## every arch.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("TunnelNetwork", size, "ants")
	var b := r.body
	var sulphur: Color = B.SULPHUR
	var wax := B.Mat.chitin(Color(0.95, 0.8, 0.3), Color.WHITE, 0.0, {"roughness": 0.35, "clearcoat": 0.6, "translucency": 0.6,
		"mottling": 0.15})
	B.mound(b, "network_hub", PackedVector2Array([Vector2(1.3, 0), Vector2(1.25, 0.6), Vector2(0.95, 1.05), Vector2(0.55, 1.15),
			Vector2(0.45, 1.0), Vector2(0.0, 0.9)]), B.soil(), 0.12, 61)
	B.part(b, B.mesh("network_hub_hole", func(): return Kit.ellipsoid(Vector3(0.42, 0.04, 0.42))), B.glow(sulphur, 1.4), Vector3(0, 1.02, 0))
	for i in 3:
		var a := float(i) / 3 * TAU - PI * 0.5
		var out := Vector3(cos(a), 0, sin(a))
		# A tunnel arm running out to an arched mouth.
		var arm := B.part(b, B.mesh("network_arm", func(): return Kit.ellipsoid(Vector3(0.45, 0.42, 0.75), Callable(), 0.6, 12, 14)),
				B.soil(true), out * 1.35 + Vector3(0, 0.4, 0), Basis.looking_at(out))
		arm.name = "Arm"
		var mouth := out * 2.05
		B.part(b, B.mesh("network_door", func(): return B._half_disc(0.34, 0.42)), B.hole(), mouth + Vector3(0, 0.0, 0),
				Basis.looking_at(-out))
		B.part(b, B.mesh("network_glow", func(): return Kit.ellipsoid(Vector3(0.24, 0.22, 0.05))), B.glow(sulphur, 2.2),
				mouth - out * 0.04 + Vector3(0, 0.15, 0), Basis.looking_at(-out))
		for k in 2:
			B.part(b, B.mesh("network_wax_ring", func(): return B._arch(0.42, 0.5, 0.07)), wax if k == 0 else B.team_plate(team),
					mouth - out * (0.12 + k * 0.28) + Vector3(0, 0.07, 0), Basis.looking_at(-out))
	B.light(b, sulphur, 1.0, 3.5, Vector3(0, 1.3, 0))
	return r
