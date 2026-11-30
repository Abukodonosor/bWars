## Debug overlay (F9): draws what the sim treats as solid. Unit circles come
## from each entity's collision radius (data "collision" block), buildings
## as their footprint rectangles, resource nodes as circles; ground, air and
## burrowed layers in different colours. Reads sim state only, so it shows
## exactly what the collision code uses.
extends MeshInstance3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

const TOGGLE_KEY := KEY_F9
const SEGMENTS := 20
const LIFT := 0.08
const COLORS := {
	"ground": Color(0.2, 1.0, 0.4),
	"air": Color(0.4, 0.7, 1.0),
	"burrowed": Color(0.8, 0.6, 0.3),
	"building": Color(1.0, 0.4, 0.2),
	"resource": Color(1.0, 0.9, 0.2),
}

var world: World
var views: EntityViews
var _mesh := ImmediateMesh.new()


func _ready() -> void:
	mesh = _mesh
	visible = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	material_override = mat


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == TOGGLE_KEY and not k.ctrl_pressed:
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_mesh.clear_surfaces()
	if not visible or world == null:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for e in world.entities():
		if not e.alive or e.hidden:
			continue
		var c := _center(e)
		if e.kind == Entity.Kind.BUILDING:
			_rect(c, Fixed.to_float(e.half_extents.x), Fixed.to_float(e.half_extents.y), COLORS["building"])
		elif e.kind == Entity.Kind.RESOURCE:
			_circle(c, Fixed.to_float(e.radius), COLORS["resource"])
		else:
			var layer := "burrowed" if e.burrowed else ("air" if e.air else "ground")
			_circle(c, Fixed.to_float(e.radius), COLORS[layer])
	_mesh.surface_end()


func _center(e: Entity) -> Vector3:
	var p: Variant = views.interpolated_position(e.id) if views != null else null
	var c: Vector3 = p if p != null else EntityViews.to_3d(e.position)
	if e.air:
		c.y = EntityViews.to_3d(e.position).y
	return c + Vector3(0, LIFT, 0)


func _circle(c: Vector3, r: float, col: Color) -> void:
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		_line(c + Vector3(cos(a0) * r, 0, sin(a0) * r), c + Vector3(cos(a1) * r, 0, sin(a1) * r), col)


func _rect(c: Vector3, hx: float, hz: float, col: Color) -> void:
	var a := c + Vector3(-hx, 0, -hz)
	var b := c + Vector3(hx, 0, -hz)
	var d := c + Vector3(hx, 0, hz)
	var e := c + Vector3(-hx, 0, hz)
	_line(a, b, col)
	_line(b, d, col)
	_line(d, e, col)
	_line(e, a, col)


func _line(a: Vector3, b: Vector3, col: Color) -> void:
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(b)
