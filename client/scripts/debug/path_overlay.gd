## Path debug overlay (Ctrl+F9; F7 is the fog toggle): for the selected
## units only, redrawn 10 times a second: the planned path (polyline and
## waypoint dots), the goal, a builder's slot and site footprint, blocked
## nav cells around the unit, its collision circle, and a label with its
## order and state (moving, blocked, waiting for a slot, repathing, arrived)
## plus its last path_failed reason. A corner line counts path_failed
## events and plans per second. Reads sim state only.
extends MeshInstance3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Construction = preload("res://sim/construction.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

const LIFT := 0.12
const CELL_WINDOW := 6
const ORDER_NAMES := ["idle", "move", "gather", "mutate", "attack-move", "build", "tunnel", "attack", "hold",
	"cast", "patrol", "surround", "hold ring"]

var world: World
var selection
var _mesh := ImmediateMesh.new()
var _labels: Array[Label3D] = []
var _corner: Label
var _t := 0.0
var _plans_before := 0
var _plans_rate := 0


func _ready() -> void:
	mesh = _mesh
	visible = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	material_override = mat
	var layer := CanvasLayer.new()
	add_child(layer)
	_corner = Label.new()
	_corner.position = Vector2(12, 120)
	_corner.add_theme_color_override("font_color", Color("ffd34a"))
	_corner.visible = false
	layer.add_child(_corner)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_F9 and k.ctrl_pressed:
		visible = not visible
		_corner.visible = visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t -= delta
	if not visible or world == null or selection == null or _t > 0.0:
		if not visible:
			for l in _labels:
				l.visible = false
		return
	_t = 0.1
	_plans_rate = (world.nav.plans - _plans_before) * 10
	_plans_before = world.nav.plans
	_corner.text = "path overlay: path_failed %d   plans/s %d" % [world.path_failed_count, _plans_rate]
	_mesh.clear_surfaces()
	var units: Array[Entity] = []
	for id in selection.ids:
		var e: Entity = world.get_entity(id)
		if e != null and e.is_unit():
			units.append(e)
	var n := units.size()
	if n > 0:
		_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in n:
			_unit(units[i])
			_label(i, units[i])
		_mesh.surface_end()
	for i in range(n, _labels.size()):
		_labels[i].visible = false


func _unit(e: Entity) -> void:
	var at := _p(e.position)
	_circle(at, Fixed.to_float(e.radius), Color(0.3, 1.0, 0.4))
	var prev := at
	for i in range(e.path_index, e.path.size()):
		var q := _p(e.path[i])
		_line(prev, q, Color(0.3, 0.8, 1.0))
		_circle(q, 0.12, Color(0.3, 0.8, 1.0))
		prev = q
	if e.order != Entity.Order.IDLE:
		_circle(_p(e.target_pos), 0.3, Color(1.0, 0.85, 0.2))
	if e.order == Entity.Order.BUILD and e.target_id >= 0:
		var site: Entity = world.get_entity(e.target_id)
		if site != null:
			var s := _p(site.position)
			var h := Vector2(Fixed.to_float(site.half_extents.x), Fixed.to_float(site.half_extents.y))
			_line(s + Vector3(-h.x, 0, -h.y), s + Vector3(h.x, 0, -h.y), Color(1.0, 0.5, 0.2))
			_line(s + Vector3(h.x, 0, -h.y), s + Vector3(h.x, 0, h.y), Color(1.0, 0.5, 0.2))
			_line(s + Vector3(h.x, 0, h.y), s + Vector3(-h.x, 0, h.y), Color(1.0, 0.5, 0.2))
			_line(s + Vector3(-h.x, 0, h.y), s + Vector3(-h.x, 0, -h.y), Color(1.0, 0.5, 0.2))
			if e.build_slot >= 0:
				var slot: Vector2i = Construction.slot_position(site, e.build_slot, e.radius)
				_circle(_p(slot), Fixed.to_float(e.radius), Color(1.0, 0.5, 0.2))
	# Blocked nav cells around the unit (red).
	var c: Vector2i = world.nav.cell_of(e.position)
	var half := Fixed.to_float(world.nav.cell) * 0.4
	for dy in range(-CELL_WINDOW, CELL_WINDOW + 1):
		for dx in range(-CELL_WINDOW, CELL_WINDOW + 1):
			if not world.nav.walkable(c.x + dx, c.y + dy):
				var m := _p(world.nav.center(Vector2i(c.x + dx, c.y + dy)))
				_line(m + Vector3(-half, 0, -half), m + Vector3(half, 0, half), Color(1.0, 0.2, 0.2))
				_line(m + Vector3(-half, 0, half), m + Vector3(half, 0, -half), Color(1.0, 0.2, 0.2))


func _label(i: int, e: Entity) -> void:
	while _labels.size() <= i:
		var new_label := Label3D.new()
		new_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		new_label.no_depth_test = true
		new_label.font_size = 28
		new_label.pixel_size = 0.01
		add_child(new_label)
		_labels.append(new_label)
	var l := _labels[i]
	l.visible = true
	l.position = _p(e.position) + Vector3(0, 1.6, 0)
	var state := "moving"
	if e.order == Entity.Order.IDLE:
		state = "arrived" if e.path.is_empty() else "idle"
	elif e.stall_ticks >= World.STALL_GIVE_UP:
		state = "blocked"
	elif e.order == Entity.Order.BUILD and e.build_slot < 0:
		state = "waiting for a slot"
	elif e.order == Entity.Order.BUILD and e.build_joined:
		state = "building"
	elif e.path_version < 0:
		state = "repathing"
	var order: String = ORDER_NAMES[e.order] if e.order < ORDER_NAMES.size() else str(e.order)
	l.text = "%s: %s" % [order, state]
	if world.last_path_fail.has(e.id):
		l.text += "\nlast fail: %s" % world.last_path_fail[e.id]


func _p(v: Vector2i) -> Vector3:
	var p := EntityViews.to_3d(v)
	return Vector3(p.x, EntityViews.ground_y(p.x, p.z) + LIFT, p.z)


func _line(a: Vector3, b: Vector3, col: Color) -> void:
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(col)
	_mesh.surface_add_vertex(b)


func _circle(c: Vector3, r: float, col: Color) -> void:
	for i in 16:
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		_line(c + Vector3(cos(a0), 0, sin(a0)) * r, c + Vector3(cos(a1), 0, sin(a1)) * r, col)
