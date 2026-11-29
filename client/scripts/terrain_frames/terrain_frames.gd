## The map's frames (schema "frames", docs/MAPS.md) painted on the ground:
## worn beetle tracks between bases, log or root guides through base
## openings, moss, sand or dry-earth patches round base areas. Rim and ridge
## bands are not painted (they read as sci-fi high ground; big props wall the
## maps now), even on an old map that still lists them. Soft visual guides only: the sim never reads frames, so units walk
## across all of them. Built once at match start into a single unshadowed
## mesh (one draw call); Low samples the bands more coarsely. Labels are
## minimap text, not drawn here.
extends Node3D

const FrameMesh = preload("frame_mesh.gd")

## Render level -> sample spacing along a band (world units).
const STEP := {"low": 3.0, "med": 2.0, "high": 1.4, "ultra": 1.2}

var drawn := 0


func build(frames: Array, height_at: Callable, level: String) -> void:
	var acc := FrameMesh.begin()
	var step: float = STEP.get(level, 1.4)
	drawn = 0
	for f: Variant in frames:
		if not f is Dictionary:
			continue
		var d: Dictionary = f
		var pts := PackedVector2Array()
		for p: Variant in d.get("points", []):
			if p is Array and (p as Array).size() == 2:
				pts.append(Vector2(float(p[0]), float(p[1])))
		match str(d.get("type", "")):
			"zone":
				if pts.size() >= 3:
					FrameMesh.zone(acc, d, pts, height_at)
					drawn += 1
			"track", "slope":
				if pts.size() >= 2:
					FrameMesh.ribbon(acc, d, pts, height_at, step)
					drawn += 1
	if (acc["i"] as PackedInt32Array).is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc["v"]
	arrays[Mesh.ARRAY_COLOR] = acc["c"]
	var normals := PackedVector3Array()
	normals.resize((acc["v"] as PackedVector3Array).size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = acc["i"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	mat.render_priority = -1
	var mi := MeshInstance3D.new()
	mi.name = "Frames"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
