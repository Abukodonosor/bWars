## Draws selected units' current order and shift-queue as coloured line
## segments with waypoint markers (SC2 style). Geometry is rebuilt each frame
## from OrderPaths data into one ImmediateMesh, which is cheap at RTS
## selection sizes. Lines sit just above the ground via ground_height(), the
## single hook to swap for terrain height once maps have it.
extends MeshInstance3D

const World = preload("res://sim/world.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

const LIFT := 0.08
const MARKER_RADIUS := 0.3

var world: World
var views: Node3D
var selected: Array[int] = []
## Lines are always drawn for queued orders; shift brightens them.
var _mesh := ImmediateMesh.new()


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	material_override = mat


static func ground_height(_x: float, _z: float) -> float:
	return 0.0


func _process(_delta: float) -> void:
	_mesh.clear_surfaces()
	if world == null:
		return
	var alpha := 0.95 if Input.is_key_pressed(KEY_SHIFT) else 0.6
	var any := false
	for id in selected:
		var u = world.get_entity(id)
		var pts := OrderPaths.waypoints(world, u)
		if pts.size() < 2:
			continue
		if not any:
			_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		var start: Variant = views.interpolated_position(id)
		var prev: Vector3 = start if start != null else EntityViews.to_3d(pts[0]["pos"])
		for i in range(1, pts.size()):
			var p := EntityViews.to_3d(pts[i]["pos"])
			var col: Color = OrderPaths.COLORS[pts[i]["kind"]]
			col.a = alpha
			_segment(prev, p, col)
			_marker(p, col)
			prev = p
	if any:
		_mesh.surface_end()


## Split into short pieces so the line can follow terrain height later.
func _segment(a: Vector3, b: Vector3, col: Color) -> void:
	var pieces := maxi(1, int(a.distance_to(b) / 2.0))
	for i in pieces:
		var p0 := a.lerp(b, float(i) / pieces)
		var p1 := a.lerp(b, float(i + 1) / pieces)
		_vertex(p0, col)
		_vertex(p1, col)


func _marker(c: Vector3, col: Color) -> void:
	var n := 12
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_vertex(c + Vector3(cos(a0), 0, sin(a0)) * MARKER_RADIUS, col)
		_vertex(c + Vector3(cos(a1), 0, sin(a1)) * MARKER_RADIUS, col)


func _vertex(p: Vector3, col: Color) -> void:
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(Vector3(p.x, ground_height(p.x, p.z) + LIFT, p.z))
