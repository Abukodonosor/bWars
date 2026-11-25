## Cosmetic combat feedback from sim events: melee strikes play the model's
## strike() (models owner's API) and ranged attacks fly a short-lived glowing
## bolt from attacker to target. Purely visual; never touches the sim.
extends Node3D

const World = preload("res://sim/world.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

const BOLT_TIME := 0.18

var world: World
## The placeholder bolt for ranged attacks. game.gd turns it off when the VFX
## system (scripts/vfx/) draws projectile trails instead.
var ranged_bolts := true
var views: Node3D
var _bolt_mat := StandardMaterial3D.new()
var _bolt_mesh := SphereMesh.new()


func _ready() -> void:
	_bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_mat.albedo_color = Color("c8ff5a")
	_bolt_mat.emission_enabled = true
	_bolt_mat.emission = Color("c8ff5a")
	_bolt_mesh.radius = 0.12
	_bolt_mesh.height = 0.24


## Call with world.events after each sim step.
func on_events(events: Array[Dictionary]) -> void:
	for ev in events:
		if ev["type"] != "attacked":
			continue
		var model: Node = views.model_of(ev["attacker"])
		# Flyers are wrapped (ground root + lifted model): look one level in.
		if model != null and not model.has_method("strike") and model.get_child_count() > 0:
			model = model.get_child(0)
		if model != null and model.has_method("strike"):
			model.call("strike")
		if ev["ranged"] and ranged_bolts:
			_bolt(ev["attacker"], ev["target"])


func _bolt(from_id: int, to_id: int) -> void:
	var a: Variant = views.bar_anchor(from_id)
	var b: Variant = views.bar_anchor(to_id)
	if a == null or b == null:
		return
	var bolt := MeshInstance3D.new()
	bolt.mesh = _bolt_mesh
	bolt.material_override = _bolt_mat
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.position = (a as Vector3) - Vector3(0, 0.3, 0)
	add_child(bolt)
	var tw := create_tween()
	tw.tween_property(bolt, "position", (b as Vector3) - Vector3(0, 0.3, 0), BOLT_TIME)
	tw.tween_callback(bolt.queue_free)
