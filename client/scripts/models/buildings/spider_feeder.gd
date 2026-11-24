## Feeder (spider drop-off): a silk hammock stretched between four stakes,
## sagging with wrapped prey, over a ring of stones.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderFeeder", size, "spiders")
	var b := r.body
	var tops := []
	for i in 4:
		var a := float(i) / 4 * TAU + PI * 0.25
		var foot := Vector3(cos(a) * 1.6, 0, sin(a) * 1.6)
		B.part(b, B.mesh("sfeed_stake", func(): return Kit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 1.4, 0)]),
				PackedFloat32Array([0.08, 0.04]), 6)), B.wood(), foot)
		tops.append(foot + Vector3(0, 1.35, 0))
	var sheet := B.part(b, B.mesh("sfeed_hammock", func(): return B.web_sheet(0.05, 0.75, 1.55, 1.3, 4)), B.silk_sheet(),
			Vector3.ZERO, Basis(Vector3.UP, PI * 0.25))
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:
		B.strand(b, tops[i], tops[(i + 1) % 4], 0.25, 0.022)
		B.strand(b, tops[i], Vector3(0, 0.8, 0), 0.1, 0.018)
	var silk := B.silk()
	for c in [[Vector3(0.2, 0.85, 0.1), 0.2], [Vector3(-0.3, 0.9, -0.2), 0.16], [Vector3(0.1, 0.95, -0.4), 0.14]]:
		B.cocoon(b, c[0], c[1], c[1] * 1.3, silk).basis = Basis(Vector3.BACK, PI * 0.45)
	for i in 4:
		B.part(b, B.mesh("sfeed_tag", func(): return Kit.ellipsoid(Vector3(0.09, 0.09, 0.09))), B.team_plate(team), tops[i])
	B.pebbles(b, 1.7, 12, 17, B.stone())
	return r
