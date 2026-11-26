## Web Trap (spider defense: a cheap close-range poison burst on ground
## enemies). Brief: ground-hugging and nearly invisible, a radial web flat on
## the ground (radius 1.0) with a few beaded venom-green droplets. No height:
## reads as a hazard, not a structure.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("WebTrap", size, "spiders")
	var b := r.body
	var web := B.part(b, B.mesh("trap_web", func(): return B._orb_web(1.9, 14, 7)), B.silk(), Vector3(0, 0.03, 0),
			Basis(Vector3.RIGHT, -PI * 0.5))
	web.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var venom := B.glow(B.VENOM, 1.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for i in 9:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.4, 1.7)
		var drop := B.part(b, B.mesh("trap_drop", func(): return Kit.ellipsoid(Vector3.ONE * 0.06, Callable(), 1.0, 6, 8)), venom,
				Vector3(cos(a) * d, 0.06, sin(a) * d))
		r.add_motion(drop, "pulse", 0.15, 2.0, i)
	# Team-coloured anchor threads at the rim.
	for i in 4:
		var a := float(i) / 4 * TAU + 0.3
		B.part(b, B.mesh("trap_anchor", func(): return Kit.ellipsoid(Vector3(0.09, 0.04, 0.09))), B.team_silk(team),
				Vector3(cos(a) * 1.9, 0.04, sin(a) * 1.9))
	return r
