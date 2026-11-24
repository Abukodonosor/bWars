## F9 collision overlay: toggles, and draws one outline per solid thing.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const CollisionOverlay = preload("res://scripts/collision_overlay.gd")


func test_overlay_toggles_and_draws_every_shape() -> void:
	var w := H.make_world(1)
	var o := CollisionOverlay.new()
	o.world = w
	o._ready()
	o._process(0.0)
	check_eq(o.mesh.get_surface_count(), 0, "hidden by default: draws nothing")
	o.visible = not o.visible  # what F9 does (no viewport in a headless test)
	o._process(0.0)
	check_eq(o.mesh.get_surface_count(), 1, "visible: one line surface")
	# 4 buildings x 4 edges + 12 circles (8 workers, 4 nodes) x 20 segments, 2 vertices per line.
	var expected := (4 * 4 + 12 * CollisionOverlay.SEGMENTS) * 2
	check_eq((o.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), expected, "one outline per entity")
	o.free()
