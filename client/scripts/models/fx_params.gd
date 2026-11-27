## Per-model shader effects (hit_flash, dissolve, damage) without instance
## uniforms: the GLES3 Compatibility renderer floods the console with
## "global_shader_parameters_instance_allocate ... instance_buffer_pos"
## errors for `instance uniform`, so the shaders use plain uniforms instead.
##
## A model shares its materials with every unit of its kind (batching). While
## any effect value is non-zero it gets private copies of its ShaderMaterials;
## when all its effects are back to zero the shared ones are restored.
extends RefCounted

const OWN := "_fx_own"     ## meta: {slot -> shared material} saved on first write
const VALS := "_fx_vals"   ## meta: {param -> value} currently non-zero


static func set_param(gi: GeometryInstance3D, param: String, value: float) -> void:
	var vals: Dictionary = gi.get_meta(VALS, {})
	if is_zero_approx(value):
		if not vals.has(param):
			return
		vals.erase(param)
	else:
		vals[param] = value
	if not gi.has_meta(OWN):
		_own(gi)
	for mat in _materials(gi):
		(mat as ShaderMaterial).set_shader_parameter(param, value)
	if vals.is_empty():
		_restore(gi)
	else:
		gi.set_meta(VALS, vals)


## Sets `param` on every GeometryInstance3D under `root`.
static func set_all(root: Node, param: String, value: float) -> void:
	for gi in root.find_children("*", "GeometryInstance3D", true, false):
		set_param(gi as GeometryInstance3D, param, value)


static func _own(gi: GeometryInstance3D) -> void:
	var saved := {}
	if gi.material_override is ShaderMaterial:
		saved[-1] = gi.material_override
		gi.material_override = gi.material_override.duplicate()
	var mi := gi as MeshInstance3D
	if mi != null:
		for s in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(s)
			if m is ShaderMaterial:
				saved[s] = m
				mi.set_surface_override_material(s, m.duplicate())
	gi.set_meta(OWN, saved)


static func _restore(gi: GeometryInstance3D) -> void:
	var saved: Dictionary = gi.get_meta(OWN, {})
	for slot: int in saved:
		if slot < 0:
			gi.material_override = saved[slot]
		else:
			(gi as MeshInstance3D).set_surface_override_material(slot, saved[slot])
	gi.remove_meta(OWN)
	gi.remove_meta(VALS)


static func _materials(gi: GeometryInstance3D) -> Array:
	var out := []
	if gi.material_override is ShaderMaterial:
		out.append(gi.material_override)
	var mi := gi as MeshInstance3D
	if mi != null:
		for s in mi.get_surface_override_material_count():
			if mi.get_surface_override_material(s) is ShaderMaterial:
				out.append(mi.get_surface_override_material(s))
	return out
