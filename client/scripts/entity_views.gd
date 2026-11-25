## Mirrors sim entities as 3D nodes: one model (via ModelFactory) plus a
## selection ring per entity, positions interpolated between sim ticks.
## Read-only with respect to the sim.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const ModelFactory = preload("res://scripts/model_factory.gd")

const PLAYER_COLORS: Array[Color] = [Color("d8432b"), Color("7b4fd6"), Color("e0b02a"), Color("2fa5c9")]
const RING_OWN := Color("4dff5e")
const RING_ENEMY := Color("ff4a3a")
const RING_NEUTRAL := Color("ffd84a")

## Terrain height at a world (x, z) point. Set by the game when a map with
## heights is loaded; flat ground (0) otherwise. Everything that places things
## on the ground (views, order lines, ghosts) goes through this one hook.
static var height_at: Callable = Callable()

var world: World
var local_player := 0

## id -> {"root": Node3D, "ring": MeshInstance3D, "height": float}
var _views: Dictionary = {}
## id -> sim position before the last step.
var _prev: Dictionary = {}
var _ring_materials: Dictionary = {}


static func player_color(owner: int) -> Color:
	return PLAYER_COLORS[owner % PLAYER_COLORS.size()] if owner >= 0 else Color("c9b48a")


static func to_3d(p: Vector2i) -> Vector3:
	var x := Fixed.to_float(p.x)
	var z := Fixed.to_float(p.y)
	return Vector3(x, ground_y(x, z), z)


static func ground_y(x: float, z: float) -> float:
	return height_at.call(x, z) if height_at.is_valid() else 0.0


## Call right before world.step().
func snapshot() -> void:
	_prev.clear()
	for e in world.entities():
		_prev[e.id] = e.position


## `alpha` is the fraction of the way to the next tick; `selected` the ids to ring.
func sync(alpha: float, selected: Array[int]) -> void:
	var live := {}
	for e in world.entities():
		live[e.id] = true
		var v: Dictionary = _views.get(e.id, {})
		if v.is_empty():
			v = _create(e)
			_views[e.id] = v
		var root: Node3D = v["root"]
		var prev: Vector2i = _prev.get(e.id, e.position)
		var target := to_3d(e.position)
		var from := to_3d(prev)
		root.position = from.lerp(target, alpha)
		if e.is_unit() and from.distance_squared_to(target) > 0.0001:
			# Face the walking direction (models face -Z).
			root.rotation.y = atan2(-(target.x - from.x), -(target.z - from.z))
		root.visible = not e.hidden
		(v["ring"] as MeshInstance3D).visible = selected.has(e.id)
		if e.kind == Entity.Kind.RESOURCE:
			_show_depletion(e, v)
		elif e.kind == Entity.Kind.BUILDING:
			# Sites rise out of the ground as construction progresses.
			var p := 1.0 if not e.constructing else 0.2 + 0.8 * float(e.build_progress) / maxi(e.build_total, 1)
			(v["model"] as Node3D).scale = Vector3(1.0, p, 1.0)
	for id: int in _views.keys():
		if not live.has(id):
			(_views[id]["root"] as Node3D).queue_free()
			_views.erase(id)


## Nodes shrink as they are mined; when low, a crystal dims and a food
## source wilts (droops and flattens), so a glance tells which to replace.
func _show_depletion(e: Entity, v: Dictionary) -> void:
	var frac := clampf(float(e.resource_amount) / maxi(maxi(e.resource_max, e.resource_amount), 1), 0.0, 1.0)
	var s := 0.45 + 0.55 * frac
	var model: Node3D = v["model"]
	var low := frac <= 0.25
	if e.resource_kind == "food" and low:
		model.scale = Vector3(s * 1.1, s * 0.6, s * 1.1)
		model.rotation.x = 0.25
	else:
		model.scale = Vector3(s, s, s)
		model.rotation.x = 0.0
	if v.get("low", false) != low:
		v["low"] = low
		for g in model.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).transparency = 0.35 if low and e.resource_kind != "food" else 0.0


## World-space point above the entity for health bars, or null if unknown.
func bar_anchor(id: int) -> Variant:
	var v: Dictionary = _views.get(id, {})
	if v.is_empty():
		return null
	return (v["root"] as Node3D).position + Vector3(0, v["height"] + 0.35, 0)


func model_of(id: int) -> Node3D:
	var v: Dictionary = _views.get(id, {})
	return v.get("model") if not v.is_empty() else null


func interpolated_position(id: int) -> Variant:
	var v: Dictionary = _views.get(id, {})
	return (v["root"] as Node3D).position if not v.is_empty() else null


func _create(e: Entity) -> Dictionary:
	var root := Node3D.new()
	root.name = "E%d_%s" % [e.id, e.type_id]
	var radius := Fixed.to_float(e.radius)
	var category := ModelFactory.Category.RESOURCE
	var worker := false
	var hover := 0.0
	match e.kind:
		Entity.Kind.UNIT:
			category = ModelFactory.Category.UNIT
			var ud: GameData.UnitDef = world.data.units[e.type_id]
			worker = ud.has_tag(GameData.TAG_WORKER)
			if ud.air:
				hover = Fixed.to_float(ud.flight_height)
		Entity.Kind.BUILDING:
			category = ModelFactory.Category.BUILDING
	var model := ModelFactory.create(e.type_id, category, player_color(e.owner), radius, worker, hover)
	root.add_child(model)
	var ring := _make_ring(radius, _ring_color(e))
	root.add_child(ring)
	add_child(root)
	return {"root": root, "model": model, "ring": ring, "height": ModelFactory.model_height(model)}


func _ring_color(e: Entity) -> Color:
	if e.owner == local_player:
		return RING_OWN
	return RING_NEUTRAL if e.owner < 0 else RING_ENEMY


func _make_ring(radius: float, color: Color) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	var r := maxf(radius, 0.35) * 1.15
	torus.inner_radius = r
	torus.outer_radius = r + clampf(r * 0.12, 0.06, 0.22)
	torus.rings = 48
	ring.mesh = torus
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.04
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _ring_materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = color
		_ring_materials[color] = mat
	ring.material_override = _ring_materials[color]
	ring.visible = false
	return ring
