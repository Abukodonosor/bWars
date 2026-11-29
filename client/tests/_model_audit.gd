## Model audit, headless: resolves every unit, hero, hero form, building and
## neutral id in data through the model library (model_factory.gd's first
## step) and lists the ids that fall back to the generic placeholder, and
## ids whose built models look identical (same mesh count and size), which
## usually means two ids share one model.
##   godot --headless --path client -s res://tests/_model_audit.gd
## Exits 1 when an id has no model (tests/test_models_cover_data.gd runs the
## same check in the client suite).
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const Library = preload("res://scripts/models/model_library.gd")


## Every data id that needs a model: units (heroes and their forms included)
## and buildings, neutral ones too.
static func data_ids() -> Array[String]:
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	var out: Array[String] = []
	for id: String in data.units:
		var u = data.units[id]
		# Ground effects (pools, zones) and hazards are drawn by the VFX layer.
		if u.has_tag("ground_effect") or u.has_tag("hazard"):
			continue
		out.append(id)
	for id: String in data.buildings:
		out.append(id)
	out.sort()
	return out


## Ids without a model (the factory would show a placeholder).
static func missing() -> Array[String]:
	var out: Array[String] = []
	for id in data_ids():
		var n: Node3D = Library.create(id, Color(0.8, 0.3, 0.2))
		if n == null:
			out.append(id)
		else:
			n.free()
	return out


## Mesh count, merged mesh size, the root scale and the first mesh's colour:
## equal only when two ids really build the same model.
static func fingerprint(n: Node) -> String:
	var meshes := 0
	var box := AABB()
	var tint := ""
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var mi := c as MeshInstance3D
			meshes += 1
			box = box.merge(mi.get_aabb())
			var m := mi.get_active_material(0)
			if tint.is_empty() and m != null:
				var col: Variant = m.get("albedo_color") if m is BaseMaterial3D else (m as ShaderMaterial).get_shader_parameter("base_color") if m is ShaderMaterial else null
				tint = str(col)
		stack.append_array(c.get_children())
	var sc: Vector3 = (n as Node3D).scale if n is Node3D else Vector3.ONE
	return "%d|%.2f|%.2f|%.2f|%.2f|%s" % [meshes, box.size.x, box.size.y, box.size.z, sc.x, tint]


func _initialize() -> void:
	var miss := missing()
	var prints := {}
	for id in data_ids():
		if miss.has(id):
			continue
		var n: Node3D = Library.create(id, Color(0.8, 0.3, 0.2))
		var f := fingerprint(n)
		n.free()
		if not prints.has(f):
			prints[f] = []
		prints[f].append(id)
	print("no model (placeholder): %d" % miss.size())
	for id in miss:
		print("  ", id)
	print("look-alike groups (same mesh count and size):")
	for f: String in prints:
		if prints[f].size() > 1:
			print("  ", ", ".join(prints[f]))
	quit(1 if not miss.is_empty() else 0)
