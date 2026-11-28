## Nest, wood and fungus props: egg clusters, larvae, resin, wax comb, fungus
## gardens, chewed wood, shelf fungus, sap drips, bark, knot-hole light shafts.
extends RefCounted

const Kit = preload("props_kit.gd")

const WAX := Color("#d9a441")
const RESIN := Color(0.77, 0.48, 0.12, 0.8)
const WOOD := Color("#8a6a42")


static func make(kind: String) -> Node3D:
	var r := Node3D.new()
	match kind:
		"egg_cluster":
			for i in 6:
				var a := TAU * i / 6.0
				Kit.part(r, Kit.sphere(0.32), Color("#f1ead2"), Vector3(cos(a) * 0.45, 0.4, sin(a) * 0.45) * Vector3(1, 1 + 0.2 * (i % 2), 1),
					Vector3(1, 1.35, 1), 0.15)
		"larva":
			var body := CapsuleMesh.new()
			body.radius = 0.28
			body.height = 1.3
			Kit.part(r, body, Color("#efe3c2"), Vector3(0, 0.3, 0), Vector3.ONE, 0.1, Vector3(0, 0, PI / 2))
		"resin_blob":
			Kit.part(r, Kit.sphere(0.7), RESIN, Vector3(0, 0.5, 0), Vector3(1, 1.4, 0.9), 0.7)
			Kit.part(r, Kit.sphere(0.35), RESIN, Vector3(0.5, 1.4, 0.1), Vector3(1, 1.2, 1), 0.7)
		"wax_comb":
			for i in 7:
				var p := Vector3.ZERO if i == 0 else Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0)) * 0.62
				Kit.part(r, Kit.cone(0.34, 0.34, 0.9 + 0.3 * (i % 2), 6), WAX, p + Vector3(0, 0.5, 0), Vector3.ONE, 0.25)
		"fungus_garden":
			for i in 8:
				var a := TAU * i / 8.0
				var p := Vector3(cos(a), 0, sin(a)) * (0.4 + 0.35 * (i % 3))
				Kit.part(r, Kit.cone(0.04, 0.06, 0.4), Color("#e8dcc0"), p + Vector3(0, 0.2, 0))
				Kit.part(r, Kit.sphere(0.18), Color("#f4f0e4"), p + Vector3(0, 0.42, 0), Vector3(1, 0.5, 1), 0.3 if i % 3 == 0 else 0.0)
		"chewed_wood":
			for i in 3:
				Kit.part(r, Kit.box(Vector3(1.2, 0.3, 0.4)), WOOD.darkened(0.1 * i), Vector3(0.3 * i, 0.15 + 0.1 * i, 0.2 * i),
					Vector3.ONE, 0.0, Vector3(0, i * 0.9, 0.2 * i))
		"shelf_fungus":
			for i in 3:
				Kit.part(r, Kit.cone(0.75 - 0.15 * i, 0.75 - 0.15 * i, 0.12, 12), Color("#b5733a").lightened(0.08 * i),
					Vector3(0, 0.8 + 0.6 * i, 0), Vector3(1, 1, 0.6))
		"sap_drip":
			Kit.part(r, Kit.sphere(0.25), Color(1.0, 0.62, 0.15, 0.85), Vector3(0, 2.6, 0), Vector3(0.8, 1.6, 0.8), 1.4)
			Kit.part(r, Kit.cone(0.6, 0.6, 0.05, 12), Color(0.85, 0.5, 0.1, 0.85), Vector3(0, 0.03, 0), Vector3.ONE, 0.9)
		"bark_chunk":
			Kit.part(r, Kit.box(Vector3(1.6, 0.5, 0.8)), Color("#4a3220"), Vector3(0, 0.25, 0), Vector3.ONE, 0.0, Vector3(0, 0.3, 0.1))
			Kit.part(r, Kit.box(Vector3(0.9, 0.4, 0.5)), Color("#5a3c26"), Vector3(0.6, 0.55, 0.2), Vector3.ONE, 0.0, Vector3(0, 1.1, -0.2))
		"light_shaft":
			# Daylight through a knot hole: an additive column, no light source.
			var col := MeshInstance3D.new()
			col.mesh = Kit.cone(1.4, 2.0, 24.0, 12)
			col.material_override = Kit.mat(Color(1.0, 0.9, 0.65, 0.09), 0.0, true)
			col.position = Vector3(0, 12.0, 0)
			col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r.add_child(col)
			Kit.part(r, Kit.cone(2.0, 2.0, 0.02, 16), Color(1.0, 0.92, 0.7, 0.25), Vector3(0, 0.04, 0), Vector3.ONE, 0.8)
		_:
			r.free()
			return null
	return r
