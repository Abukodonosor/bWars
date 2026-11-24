## Root script for static models (buildings, resource nodes): small ambient
## motion so bases look alive (pulsing glows, breathing egg sacs, swaying
## silk) plus the set_team_color() hook the model factory calls.
extends Node3D

const Mat := preload("res://scripts/models/chitin_materials.gd")

## Entries: {node, kind: "pulse"|"bob"|"sway", amp, speed, phase, rest}.
var motions: Array[Dictionary] = []
var _time := 0.0


func add_motion(node: Node3D, kind: String, amp: float, speed: float, phase := 0.0) -> void:
	motions.append({"node": node, "kind": kind, "amp": amp, "speed": speed, "phase": phase,
		"rest": node.transform})


func set_team_color(color: Color) -> void:
	Mat.retint(self, color)


func _ready() -> void:
	_time = randf() * 10.0


func _process(delta: float) -> void:
	_time += delta
	for m in motions:
		var n: Node3D = m.node
		var rest: Transform3D = m.rest
		var w: float = sin(_time * m.speed + m.phase) * m.amp
		match m.kind:
			"pulse":
				n.transform = Transform3D(rest.basis.scaled(Vector3.ONE * (1.0 + w)), rest.origin)
			"bob":
				n.transform = Transform3D(rest.basis, rest.origin + Vector3(0, w, 0))
			"sway":
				n.transform = Transform3D(rest.basis * Basis(Vector3.BACK, w), rest.origin)
