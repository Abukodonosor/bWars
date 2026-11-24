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

## Turn rate for the facing interpolation (rad/s) and how fast it eases in.
## SC2 units snap round quickly but never pop: a capped, eased turn.
const TURN_RATE := 9.0
const TURN_EASE := 14.0

## id -> {"root": Node3D, "ring": MeshInstance3D, "height": float, "yaw": float}
var _views: Dictionary = {}
## Ids the sim reported dead this step: their models play a death instead of
## vanishing (combat_fx marks them from "died" events).
var _dying: Dictionary = {}
var _last_sync_usec := 0
## Unit types of the factions in this match, pre-built one per frame so the
## first spawn of a type does not hitch (null = not collected yet).
var _warm_queue: Variant = null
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
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_sync_usec) / 1e6, 0.0, 0.1) if _last_sync_usec > 0 else 0.0
	_last_sync_usec = now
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
		if e.is_unit():
			_turn(e, v, root, from, target, dt)
		root.visible = not e.hidden
		(v["ring"] as MeshInstance3D).visible = selected.has(e.id)
		if e.kind == Entity.Kind.RESOURCE:
			var s := 0.45 + 0.55 * clampf(e.resource_amount / 1500.0, 0.0, 1.0)
			(v["model"] as Node3D).scale = Vector3(s, s, s)
		elif e.kind == Entity.Kind.BUILDING:
			_sync_building(e, v["model"])
	for id: int in _views.keys():
		if not live.has(id):
			_remove(id)
	_warm_next()


## Queues every unit type of the factions present (their trainable and
## mutated forms), then builds one per call.
func _warm_next() -> void:
	if _warm_queue == null:
		var factions := {}
		for e in world.entities():
			var def: Variant = world.data.units.get(e.type_id) if e.is_unit() else world.data.buildings.get(e.type_id)
			if def != null and str(def.faction) != "":
				factions[str(def.faction)] = true
		var q: Array[String] = []
		for id: String in world.data.units:
			if factions.has(str(world.data.units[id].faction)) and not q.has(id):
				q.append(id)
		_warm_queue = q
	var queue: Array[String] = _warm_queue
	if not queue.is_empty():
		ModelFactory.warm(queue.pop_front())


## Construction stage and damage state from the sim. Models without the
## stage API just rise out of the ground.
func _sync_building(e: Entity, model: Node3D) -> void:
	var p := 1.0 if not e.constructing else float(e.build_progress) / maxi(e.build_total, 1)
	if not model.has_method("set_construction"):
		model.scale = Vector3(1.0, 0.2 + 0.8 * p, 1.0)
		return
	model.call("set_construction", p)
	var bd = world.data.buildings.get(e.type_id)
	if bd != null and bd.hp > 0 and not e.constructing:
		model.call("set_damage", 1.0 - clampf(float(e.hp) / bd.hp, 0.0, 1.0))


## Facing from sim state: the sim's own facing when it exposes one, else the
## movement direction of the last tick, else toward the attack target. The
## model turns toward it at a capped rate, so path corners and retargets
## read as turns, not pops.
func _turn(e: Entity, v: Dictionary, root: Node3D, from: Vector3, target: Vector3, dt: float) -> void:
	var want: Variant = sim_facing(e)
	if want == null and from.distance_squared_to(target) > 0.000025:
		want = atan2(-(target.x - from.x), -(target.z - from.z))
	if want == null:
		var t: Entity = world.get_entity(e.attack_target) if e.attack_target >= 0 else null
		if t != null:
			var tp := to_3d(t.position)
			var p := root.position
			if Vector2(tp.x - p.x, tp.z - p.z).length_squared() > 0.0001:
				want = atan2(-(tp.x - p.x), -(tp.z - p.z))
	var yaw: float = v.get("yaw", root.rotation.y)
	if want != null:
		if dt <= 0.0:
			yaw = want
		else:
			var diff := wrapf(float(want) - yaw, -PI, PI)
			var step := diff * (1.0 - exp(-TURN_EASE * dt))
			yaw += clampf(step, -TURN_RATE * dt, TURN_RATE * dt)
	v["yaw"] = yaw
	root.rotation.y = yaw


## The sim's facing for `e` as a model yaw, or null when the sim has none.
## Accepts a `facing` angle (float radians or Fixed int, measured from +x
## toward +y in sim space) or a direction vector, and a `velocity` vector.
static func sim_facing(e: Entity) -> Variant:
	var f: Variant = e.get("facing")
	var dir := Vector2.ZERO
	if f is float:
		dir = Vector2(cos(f), sin(f))
	elif f is int:
		var a := Fixed.to_float(f)
		dir = Vector2(cos(a), sin(a))
	elif f is Vector2 or f is Vector2i:
		dir = Vector2(f)
	if dir == Vector2.ZERO:
		var vel: Variant = e.get("velocity")
		if vel is Vector2 or vel is Vector2i:
			dir = Vector2(vel)
	if dir.length_squared() < 1e-6:
		return null
	return atan2(-dir.x, -dir.y)


## Marks an entity as killed this step (call before the next sync()).
func mark_dying(id: int) -> void:
	_dying[id] = true


func _remove(id: int) -> void:
	var v: Dictionary = _views[id]
	_views.erase(id)
	var root: Node3D = v["root"]
	if not _dying.has(id):
		root.queue_free()
		return
	_dying.erase(id)
	(v["ring"] as MeshInstance3D).visible = false
	var rig := animated_model(v["model"])
	if rig == null or not rig.has_method("die"):
		root.queue_free()
		return
	# The corpse stays in the world until its death animation is over.
	var t: float = rig.call("die")
	root.name = "Corpse_%d" % id
	get_tree().create_timer(t).timeout.connect(root.queue_free)


## The node with the animation API (strike/hit/die): flyers are wrapped in a
## ground root with the model one level in.
static func animated_model(model: Node) -> Node:
	if model == null:
		return null
	if model.has_method("die") or model.has_method("strike"):
		return model
	for c in model.get_children():
		if c.has_method("die") or c.has_method("strike"):
			return c
	return model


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
