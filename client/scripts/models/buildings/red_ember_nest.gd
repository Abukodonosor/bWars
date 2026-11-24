## Ember Nest (mutates red workers into fire spitters): a small volcanic cone
## of baked red clay with glowing ember cracks and a burning crater.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("EmberNest", size, "ants")
	var b := r.body
	var glow_c: Color = B.GLOW.fire
	var clay := B.Mat.matte(Color(0.42, 0.18, 0.1), {"mottling": 0.4, "mottle_scale": 4.0, "pitting": 0.3, "pit_scale": 20.0})
	var profile := PackedVector2Array([Vector2(1.9, 0), Vector2(1.6, 0.35), Vector2(1.0, 1.1), Vector2(0.62, 1.9),
		Vector2(0.55, 2.05), Vector2(0.4, 1.95), Vector2(0.0, 1.7)])
	B.mound(b, "ember", profile, clay, 0.2, 57)
	B.part(b, B.mesh("ember_crater", func(): return Kit.ellipsoid(Vector3(0.45, 0.1, 0.45))), B.glow(glow_c, 4.0), Vector3(0, 1.92, 0))
	# Lava veins: glowing ribs running down the cone.
	for a in [0.4, 1.7, 2.9, 4.3, 5.4]:
		B.part(b, B.mesh("ember_vein", func(): return B.rib(profile, 1.7)), B.glow(glow_c, 2.2), Vector3.ZERO,
				Basis(Vector3.UP, a).scaled(Vector3(0.55, 1, 0.55)))
	B.light(b, glow_c, 1.6, 4.0, Vector3(0, 2.4, 0))
	B.entrance(b, Vector3(0, 0, -1.75), 0.0, 0.4, 0.42, team, clay)
	B.pebbles(b, 2.0, 10, 19, B.Mat.matte(Color(0.18, 0.12, 0.1)))
	return r
