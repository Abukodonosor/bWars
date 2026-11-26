## Builds the 3D model for an entity type.
##
## The game never loads meshes directly, so real models (Agent D, under
## client/assets and client/scripts/models) can land without touching game
## code. Lookup order, first hit wins:
##   1. res://scripts/models/model_library.gd
##        static func create(type_id: String, team_color: Color) -> Node3D  (null = not covered)
##   2. res://assets/models/<type_id>.tscn, then .glb, then .gltf
##   3. a primitive placeholder sized from data (buildings: procedural model)
## Model conventions: origin on the ground at the footprint centre, facing -Z,
## 1 unit = 1 m. If the root has set_team_color(Color) it is called.
## Flyers: `hover` is the data flight_height. The returned root stays on the
## ground with a shadow blob; the model inside is lifted by `hover`. Models
## themselves never bake in a hover (agreed with the models owner).
extends RefCounted

const LIBRARY_PATH := "res://scripts/models/model_library.gd"
const MODEL_DIR := "res://assets/models"
const PROCEDURAL_BUILDING := "res://scripts/models/buildings/procedural_building.gd"
const MODEL_EXTENSIONS: Array[String] = ["tscn", "glb", "gltf"]

enum Category { UNIT, BUILDING, RESOURCE }

const RESOURCE_COLORS := {
	"food": Color(0.45, 0.78, 0.3),
	"minerals": Color(0.35, 0.7, 1.0),
}

## type_id -> PackedScene, or null when no scene exists (cached misses too, so
## we only hit the filesystem once per type).
static var _scene_cache: Dictionary = {}
static var _library: GDScript = null
static var _library_checked := false


## `radius` is the data footprint in world units; `is_worker` only changes the
## placeholder shape.
## `species` (optional, e.g. "red_ants") picks the species' look where the
## model has one (red ant buildings in scorched clay, yellow in ochre).
static func create(type_id: String, category: Category, team_color: Color, radius: float,
		is_worker: bool = false, hover: float = 0.0, species: String = "") -> Node3D:
	var model := _from_library(type_id, team_color, species)
	if model == null:
		model = _from_scene(type_id)
	if model == null:
		model = _placeholder(category, type_id, team_color, radius, is_worker)
	elif model.has_method("set_team_color"):
		model.call("set_team_color", team_color)
	if hover <= 0.0:
		return model
	var root := Node3D.new()
	root.name = "Flyer_%s" % type_id
	model.position.y = hover
	root.add_child(model)
	root.add_child(shadow_blob(radius))
	return root


## Pre-builds a type's model (geometry caches) without showing it.
static func warm(type_id: String) -> void:
	_load_library()
	if _library != null and _library.has_method("warm"):
		_library.call("warm", type_id)


## Dark soft disc on the ground under a flyer, so its position reads.
static func shadow_blob(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "ShadowBlob"
	var disc := CylinderMesh.new()
	disc.top_radius = radius * 0.9
	disc.bottom_radius = radius * 0.9
	disc.height = 0.02
	mi.mesh = disc
	mi.position.y = 0.02
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0, 0, 0, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	return mi


## Height of the model's bounding box, for health bar placement.
static func model_height(model: Node3D) -> float:
	return maxf(model_aabb(model).end.y, 0.5)


## Bounding box of all meshes under the model, in the model's space.
static func model_aabb(model: Node3D) -> AABB:
	return _merged_aabb(model, Transform3D.IDENTITY)


static func _load_library() -> void:
	if not _library_checked:
		_library_checked = true
		if ResourceLoader.exists(LIBRARY_PATH):
			_library = load(LIBRARY_PATH)


static func _from_library(type_id: String, team_color: Color, species := "") -> Node3D:
	_load_library()
	if _library == null:
		return null
	var node: Variant = _library.call("create", type_id, team_color, species)
	return node as Node3D


static func _from_scene(type_id: String) -> Node3D:
	if not _scene_cache.has(type_id):
		_scene_cache[type_id] = null
		for ext in MODEL_EXTENSIONS:
			var path := "%s/%s.%s" % [MODEL_DIR, type_id, ext]
			if ResourceLoader.exists(path):
				_scene_cache[type_id] = load(path)
				break
	var scene: PackedScene = _scene_cache[type_id]
	return scene.instantiate() as Node3D if scene != null else null


## Readable stand-ins: workers are small capsules, fighters taller capsules with
## a darker team colour, resources crystals/mounds. Buildings get a procedural
## model from their role and faction instead.
static func _placeholder(category: Category, type_id: String, team_color: Color, radius: float,
		is_worker: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Placeholder_%s" % type_id
	match category:
		Category.UNIT:
			var cap := CapsuleMesh.new()
			cap.radius = radius * 0.8
			cap.height = radius * (2.2 if is_worker else 3.2)
			var color := team_color.lightened(0.2) if is_worker else team_color.darkened(0.15)
			_add_mesh(root, cap, color, Vector3(0, cap.height / 2.0, 0))
			# A nose so facing and type read at RTS distance.
			var head := SphereMesh.new()
			head.radius = radius * 0.45
			head.height = radius * 0.9
			_add_mesh(root, head, color.darkened(0.35), Vector3(0, cap.height * 0.75, -radius * 0.6))
		Category.BUILDING:
			# Never the generic dome: a shape inferred from the id's role
			# keywords and faction prefix (tower = spire, forge = chimney ...).
			root.free()
			var proc: GDScript = load(PROCEDURAL_BUILDING)
			return proc.call("build", type_id, team_color, "", radius / 2.0)
		Category.RESOURCE:
			var kind := type_id.trim_suffix("_node")
			var color: Color = RESOURCE_COLORS.get(kind, Color.GRAY)
			if kind == "minerals":
				for i in 3:
					var prism := PrismMesh.new()
					prism.size = Vector3(radius * 0.6, radius * (1.4 - i * 0.3), radius * 0.6)
					var offset := Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * radius * 0.4
					_add_mesh(root, prism, color, offset + Vector3(0, prism.size.y / 2.0, 0))
			else:
				var mound := SphereMesh.new()
				mound.radius = radius
				mound.height = radius * 0.9
				_add_mesh(root, mound, color, Vector3(0, radius * 0.2, 0))
	return root


static func _add_mesh(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	mi.material_override = mat
	parent.add_child(mi)


static func _merged_aabb(node: Node, xform: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	if node is VisualInstance3D:
		out = xform * (node as VisualInstance3D).get_aabb()
		first = false
	for child in node.get_children():
		if child is Node3D:
			var sub := _merged_aabb(child, xform * (child as Node3D).transform)
			if sub.size != Vector3.ZERO:
				out = sub if first else out.merge(sub)
				first = false
	return out
