## Ground decals: flat detail laid just above the ground near props, all
## MultiMesh like the other families. Cracks radiating from a point, a
## scorch mark, scattered gravel, grass tufts (crossed blades that sway; the
## cheap stand-in for billboards, readable from any camera angle) and clods.
extends RefCounted

const Kit = preload("prop_kit.gd")

const Y := 0.03
const CRACK := Color("#3a2c20")
const SCORCH := Color("#231c17")
const ASH := Color("#4a4038")
const GRAVEL := Color("#8a8378")
const TUFT := Color("#6f9e3c")
const CLOD := Color("#6b5238")


static func build(kind: String) -> ArrayMesh:
	var a := Kit.begin()
	match kind:
		"decal_cracks":
			for i in 7:
				var ang := TAU * i / 7.0 + 0.2 * (i % 2)
				var l := 0.9 + 0.5 * (i % 3)
				Kit.add(a, Kit.box(Vector3(l, 0.01, 0.05)), Kit.at(Vector3(cos(ang) * l * 0.5, Y, sin(ang) * l * 0.5), Vector3.ONE,
					Vector3(0, -ang, 0)), CRACK)
				var bx := Vector3(cos(ang), 0, sin(ang)) * l * 0.8
				Kit.add(a, Kit.box(Vector3(0.4, 0.01, 0.03)), Kit.at(bx + Vector3(0, Y, 0), Vector3.ONE, Vector3(0, -ang - 0.6, 0)), CRACK)
		"decal_scorch":
			Kit.add(a, Kit.cyl(1.0, 1.0, 0.01, 14), Kit.at(Vector3(0, Y, 0)), ASH)
			Kit.add(a, Kit.cyl(0.65, 0.65, 0.012, 12), Kit.at(Vector3(0.1, Y + 0.004, -0.05)), SCORCH)
			for i in 5:
				var ang := TAU * i / 5.0
				Kit.add(a, Kit.cyl(0.25, 0.25, 0.01, 8), Kit.at(Vector3(cos(ang) * 0.95, Y, sin(ang) * 0.95)), ASH.darkened(0.1))
		"decal_gravel":
			for i in 12:
				var ang := TAU * i / 12.0 * 2.7
				var r := 0.15 + 0.8 * fmod(i * 0.37, 1.0)
				Kit.add(a, Kit.sphere(0.06 + 0.03 * (i % 3), 5, 3), Kit.at(Vector3(cos(ang) * r, 0.02, sin(ang) * r), Vector3(1, 0.5, 1)),
					GRAVEL.lerp(Color("#b2a894"), float(i % 4) / 4.0))
		"decal_tuft":
			for i in 3:
				var ang := PI * i / 3.0
				Kit.add(a, Kit.box(Vector3(0.6, 0.55, 0.01)), Kit.at(Vector3(0, 0.27, 0), Vector3.ONE, Vector3(0, ang, 0)),
					TUFT.lightened(0.05 * i), 0.0, 1.0)
			for i in 5:
				var ang := TAU * i / 5.0
				Kit.add(a, Kit.cyl(0.0, 0.03, 0.7, 3), Kit.at(Vector3(cos(ang) * 0.12, 0.33, sin(ang) * 0.12), Vector3.ONE,
					Vector3(sin(ang) * 0.35, 0, -cos(ang) * 0.35)), TUFT.darkened(0.08), 0.0, 1.0)
		"decal_clods":
			for i in 6:
				var ang := TAU * i / 6.0 + 0.5
				var r := 0.25 + 0.4 * (i % 3) / 2.0
				Kit.add(a, Kit.box(Vector3(0.18, 0.1, 0.15) * (1.0 + 0.3 * (i % 2))), Kit.at(Vector3(cos(ang) * r, 0.04, sin(ang) * r),
					Vector3.ONE, Vector3(0.3 * i, ang, 0.2)), CLOD.darkened(0.06 * (i % 3)))
		_:
			return null
	return Kit.finish(a)
