## Order feedback rings, pooled (no node or material is created per click):
##   * a pulse when an order is given: on a target it shrinks onto it
##     (enemy red, friendly green, resource yellow, spell in the spell's
##     colour), on the ground it expands (move green, attack-move red);
##     ~0.6 s, then the ring goes back to the pool;
##   * thin persistent rings on the current attack targets of the selected
##     units, for as long as they attack.
## Rings sit on the terrain and are sized to the target's collision radius
## or building footprint. Low quality keeps fewer pulses and no persistent
## rings.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("entity_views.gd")
const RenderSettings = preload("render_settings.gd")

const PULSE_SECONDS := 0.6
const POOL := 10
const LOW_POOL := 4
const PERSISTENT := 8
const ENEMY := Color("ff4a3a")
const FRIEND := Color("4dff5e")
const RESOURCE := Color("ffd34a")

var world: World
var views: Node3D

## Each pulse: {"node", "mat", "t", "from", "to", "color", "id" (followed entity or -1), "at"}.
var _pulses: Array[Dictionary] = []
var _held: Array[MeshInstance3D] = []
var _mesh: TorusMesh


func _ready() -> void:
	_mesh = TorusMesh.new()
	_mesh.inner_radius = 0.9
	_mesh.outer_radius = 1.0
	_mesh.rings = 48
	for i in POOL:
		var n := _make(0.0)
		_pulses.append({"node": n, "mat": n.material_override, "t": -1.0, "from": 1.0, "to": 1.0,
			"color": Color.WHITE, "id": -1, "at": Vector3.ZERO})
	for i in PERSISTENT:
		_held.append(_make(0.55))
	# Chained ring under encircled units (docs/SURROUND.md).
	var rings := preload("encircle_rings.gd").new()
	rings.name = "EncircleRings"
	rings.world = world
	rings.views = views
	add_child(rings)


## Ring radius for an entity: its footprint for buildings, else its radius.
static func radius_of(e: Entity) -> float:
	if e.half_extents != Vector2i.ZERO:
		return Fixed.to_float(maxi(e.half_extents.x, e.half_extents.y)) * 1.15
	return maxf(Fixed.to_float(e.radius) * 1.3, 0.45)


## Order on an entity: a ring shrinking onto it.
func on_target(e: Entity, color: Color, from_radius := 0.0) -> void:
	var r := radius_of(e)
	_start(_pos_of(e), maxf(from_radius, r * 1.8), r, color, e.id)


## Order on the ground: a ring expanding from the point.
func on_ground(at: Vector3, color: Color) -> void:
	_start(Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.08, at.z), 0.4, 1.8, color, -1)


## A spell on a point: its area ring collapsing to the point.
func on_point(at: Vector3, from_r: float, to_r: float, color: Color) -> void:
	_start(Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.08, at.z), from_r, to_r, color, -1)


## Pulses showing now (tests): [{"color", "radius", "id"}].
func active() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in _pulses:
		if p["t"] >= 0.0:
			out.append({"color": p["color"], "radius": (p["node"] as MeshInstance3D).scale.x, "id": p["id"]})
	return out


func held_count() -> int:
	var n := 0
	for h in _held:
		if h.visible:
			n += 1
	return n


## Persistent rings on what the selected units are attacking.
func show_attack_targets(selected: Array[int]) -> void:
	var used := 0
	if RenderSettings.current_level != "low":
		var seen := {}
		for id in selected:
			var u := world.get_entity(id)
			if u == null or not u.is_unit() or u.attack_target < 0 or seen.has(u.attack_target):
				continue
			if u.order != Entity.Order.ATTACK and u.order != Entity.Order.ATTACK_MOVE and u.order != Entity.Order.IDLE \
					and u.order != Entity.Order.HOLD:
				continue
			var t := world.get_entity(u.attack_target)
			if t == null or used >= _held.size():
				continue
			seen[u.attack_target] = true
			var h := _held[used]
			var r := radius_of(t)
			h.position = _pos_of(t)
			h.scale = Vector3(r, 0.12, r)
			h.visible = true
			used += 1
	for i in range(used, _held.size()):
		_held[i].visible = false


func _process(delta: float) -> void:
	# A hitch frame (first build of a model) must not eat a whole pulse.
	delta = minf(delta, 1.0 / 30.0)
	for p in _pulses:
		if p["t"] < 0.0:
			continue
		p["t"] += delta
		var k: float = clampf(p["t"] / PULSE_SECONDS, 0.0, 1.0)
		var n: MeshInstance3D = p["node"]
		if p["t"] >= PULSE_SECONDS:
			p["t"] = -1.0
			n.visible = false
			n.remove_from_group(&"order_markers")
			continue
		var eased := 1.0 - pow(1.0 - k, 3.0)
		var r: float = lerpf(p["from"], p["to"], eased)
		if int(p["id"]) >= 0:
			var e := world.get_entity(p["id"])
			if e != null:
				p["at"] = _pos_of(e)
		n.position = p["at"]
		n.scale = Vector3(r, 0.15, r)
		var c: Color = p["color"]
		(p["mat"] as StandardMaterial3D).albedo_color = Color(c, 1.0 - k * k)


func _start(at: Vector3, from_r: float, to_r: float, color: Color, id: int) -> void:
	var limit := LOW_POOL if RenderSettings.current_level == "low" else POOL
	# Free slot, else the oldest one.
	var pick := -1
	var oldest := -1.0
	for i in limit:
		var t: float = _pulses[i]["t"]
		if t < 0.0:
			pick = i
			break
		if t > oldest:
			oldest = t
			pick = i
	var p := _pulses[pick]
	p["t"] = 0.0
	p["from"] = from_r
	p["to"] = to_r
	p["color"] = color
	p["id"] = id
	p["at"] = at
	var n: MeshInstance3D = p["node"]
	n.visible = true
	n.position = at
	n.scale = Vector3(from_r, 0.15, from_r)
	n.set_meta("color", color)
	n.add_to_group(&"order_markers")
	(p["mat"] as StandardMaterial3D).albedo_color = color


func _pos_of(e: Entity) -> Vector3:
	var p: Variant = views.interpolated_position(e.id) if views != null else null
	var at: Vector3 = p if p != null else EntityViews.to_3d(e.position)
	return Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.08, at.z)


func _make(alpha: float) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = "TargetRing"
	n.mesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(ENEMY, alpha) if alpha > 0.0 else Color.WHITE
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible = false
	add_child(n)
	return n
