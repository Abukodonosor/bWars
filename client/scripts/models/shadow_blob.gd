## Soft blob shadow helper. Any model (flyers especially) can add one under
## itself; it sits just above the ground so it never z-fights the terrain.
extends RefCounted

const SHADER := preload("res://assets/shaders/shadow_blob.gdshader")

static var _mesh: QuadMesh
static var _materials: Dictionary = {}


## Flat blob of the given radius at the parent's origin (the ground).
static func make(radius: float, opacity := 0.45) -> MeshInstance3D:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2.ONE
		_mesh.orientation = PlaneMesh.FACE_Y
	if not _materials.has(opacity):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("opacity", opacity)
		_materials[opacity] = m
	var mi := MeshInstance3D.new()
	mi.name = "ShadowBlob"
	mi.mesh = _mesh
	mi.material_override = _materials[opacity]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.015
	mi.scale = Vector3(radius * 2.0, 1.0, radius * 2.0)
	return mi
