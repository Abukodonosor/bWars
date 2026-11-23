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
const MARKER_RADIUS := 0.32
## Ribbon half-width in world units; GL lines are 1 px and vanish at RTS range.
const HALF_WIDTH := 0.07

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
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat


static func ground_height(x: float, z: float) -> float:
	return EntityViews.ground_y(x, z)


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
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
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


## A flat ribbon split into short pieces so it can follow terrain height.
func _segment(a: Vector3, b: Vector3, col: Color) -> void:
	var dir := Vector3(b.x - a.x, 0, b.z - a.z)
	if dir.length_squared() < 0.0001:
		return
	var side := Vector3(-dir.z, 0, dir.x).normalized() * HALF_WIDTH
	var pieces := maxi(1, int(dir.length() / 2.0))
	for i in pieces:
		var p0 := a.lerp(b, float(i) / pieces)
		var p1 := a.lerp(b, float(i + 1) / pieces)
		_quad(p0 - side, p0 + side, p1 + side, p1 - side, col)


## A filled disc with a darker rim so markers read on any ground colour.
func _marker(c: Vector3, col: Color) -> void:
	var n := 14
	var rim := col.darkened(0.5)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		_vertex(c, col)
		_vertex(c + o0 * MARKER_RADIUS * 0.75, col)
		_vertex(c + o1 * MARKER_RADIUS * 0.75, col)
		_quad(c + o0 * MARKER_RADIUS * 0.75, c + o0 * MARKER_RADIUS, c + o1 * MARKER_RADIUS, c + o1 * MARKER_RADIUS * 0.75, rim)


func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color) -> void:
	for p in [p0, p1, p2, p0, p2, p3]:
		_vertex(p, col)


func _vertex(p: Vector3, col: Color) -> void:
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(Vector3(p.x, ground_height(p.x, p.z) + LIFT, p.z))
