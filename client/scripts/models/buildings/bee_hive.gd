## Bee Hive (PLACEHOLDER id: bees are not in data yet): a tower of stacked
## wax combs, hexagon cells brimming with glowing honey, team-banded.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")


static func build(team: Color, size := 1.0) -> Node3D:
	var r := B.root("BeeHive", size, "bees")
	var b := r.body
	var wax := B.wax()
	var honey := B.glow(B.GLOW.honey, 0.35)
	for k in 4:
		var rings := 3 - k / 2
		B.comb(b, Vector3(0.1 * (k % 2), k * 0.55, 0.0), rings, 0.42, 0.55, wax, honey if k == 3 else null)
	B.part(b, B.mesh("bhive_band", func(): return B._ring_xz(1.15, 0.07)), B.team_plate(team), Vector3(0, 1.1, 0))
	B.entrance(b, Vector3(0, 0, -1.5), 0.0, 0.3, 0.3, team, wax)
	B.light(b, B.GLOW.honey, 0.4, 2.5, Vector3(0, 2.6, 0))
	return r
