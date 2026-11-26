## Evolution Spire (ant_upgrade_spire; the tier-2 gate, research).
## Brief: the tallest ant structure, a slender twisted earthen spire wrapped
## in stacked resin rings, with a glowing amber orb at the tip that pulses.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("EvolutionSpire", size, "ants")
	var b := r.body
	B.mound(b, "spire_foot", PackedVector2Array([Vector2(1.4, 0), Vector2(1.1, 0.35), Vector2(0.7, 0.6), Vector2(0.0, 0.7)]),
			B.soil(true), 0.18, 33)
	B.spire(b, "ant_spire", 5.6, 0.75, B.soil(), 1.4, 9)
	# Stacked resin rings up the spire.
	for k in 6:
		var y := 0.9 + k * 0.72
		var rr := 0.75 * (1.0 - y / 5.6 * 0.85) + 0.07
		B.part(b, B.mesh("spire_ring_%d" % k, func(): return B._ring_xz(rr, 0.06 - k * 0.004)), B.resin(0.6),
				Vector3(sin(y / 5.6 * 1.4 * PI) * 0.13, y, cos(y / 5.6 * 1.4 * PI) * 0.13 - 0.13))
	B.part(b, B.mesh("spire_team_band", func(): return B._ring_xz(0.72, 0.08)), B.team_plate(team), Vector3(0, 0.62, 0))
	var orb := B.gem(r, b, Vector3(0.0, 5.75, -0.1), 0.26, B.glow(B.main_glow(), 3.2))
	r.add_motion(orb, "pulse", 0.12, 1.2)
	B.light(b, B.main_glow(), 1.2, 3.5, Vector3(0, 5.8, 0))
	B.entrance(b, Vector3(0, 0, -0.95), 0.0, 0.28, 0.34, team, null)
	return r
