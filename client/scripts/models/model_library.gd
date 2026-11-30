## Adapter for Agent C's client/scripts/model_factory.gd, which looks for
## `static func create(type_id, team_color) -> Node3D` here and falls back to
## primitives on null. Kept separate so the registry API can evolve freely.
extends RefCounted

const Registry := preload("res://scripts/models/model_registry.gd")
const AttackDefaults := preload("res://scripts/models/attack_defaults.gd")
const FoodLooks := preload("res://scripts/models/food_looks.gd")


static func warm(type_id: String) -> void:
	Registry.warm_up(type_id)


static func create(type_id: String, team_color: Color, species := "") -> Node3D:
	var node := Registry.try_build(type_id, team_color, species)
	if node != null:
		# Units without a fitting own attack animation get the data-driven one.
		AttackDefaults.apply(node, type_id, Registry.unit_spec(type_id, species))
		FoodLooks.apply(AttackDefaults.find_rig(node), type_id)
	return node
