## Adapter for Agent C's client/scripts/model_factory.gd, which looks for
## `static func create(type_id, team_color) -> Node3D` here and falls back to
## primitives on null. Kept separate so the registry API can evolve freely.
extends RefCounted

const Registry := preload("res://scripts/models/model_registry.gd")


static func warm(type_id: String) -> void:
	Registry.warm_up(type_id)


static func create(type_id: String, team_color: Color, species := "") -> Node3D:
	return Registry.try_build(type_id, team_color, species)
