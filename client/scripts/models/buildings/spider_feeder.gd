## Feeder (spider economy: second drop-off, +25 food a minute).
## Brief: a wide horizontal sheet web stretched between four leaning posts,
## wrapped prey bundles caught in it, faint teal dewdrops glinting on the
## threads. Low and wide but airy, not a mound.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("SpiderFeeder", size, "spiders")
	var b := r.body
	var tops := []
	for i in 4:
		var a := float(i) / 4 * TAU + PI * 0.25
		var foot := Vector3(cos(a) * 1.5, 0, sin(a) * 1.5)
		var top := Vector3(cos(a) * 1.95, 1.2, sin(a) * 1.95)   # leaning outward
		B.part(b, B.mesh("sfeed_post_%d" % i, func(): return Kit.tube(PackedVector3Array([foot, top]), PackedFloat32Array([0.09, 0.05]), 6)),
				B.bone(), Vector3.ZERO)
		tops.append(top)
	var sheet := B.part(b, B.mesh("sfeed_sheet", func(): return B.web_sheet(0.05, 0.75, 2.0, 1.15, 4)), B.silk_sheet(),
			Vector3.ZERO, Basis(Vector3.UP, PI * 0.25))
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:
		B.strand(b, tops[i], tops[(i + 1) % 4], 0.25, 0.022)
	var silk := B.silk()
	for c in [[Vector3(0.3, 0.85, 0.1), 0.2], [Vector3(-0.4, 0.88, -0.25), 0.16], [Vector3(0.1, 0.92, -0.55), 0.14], [Vector3(-0.2, 0.9, 0.5), 0.12]]:
		B.cocoon(b, c[0], c[1], c[1] * 1.3, silk).basis = Basis(Vector3.BACK, PI * 0.45)
	var dew := B.glow(B.SILK_TEAL, 1.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for i in 12:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.5, 1.8)
		B.part(b, B.mesh("sfeed_dew", func(): return Kit.ellipsoid(Vector3.ONE * 0.035, Callable(), 1.0, 5, 6)), dew,
				Vector3(cos(a) * d, 0.78 + d * 0.2, sin(a) * d))
	for i in 4:
		B.part(b, B.mesh("sfeed_tag", func(): return Kit.ellipsoid(Vector3(0.08, 0.16, 0.03))), B.team_silk(team), tops[i] + Vector3(0, -0.18, 0))
	return r
