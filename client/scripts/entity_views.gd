## Mirrors sim entities as 3D nodes: one model (via ModelFactory) per entity,
## positions and facing interpolated between sim ticks (rendering runs at the
## display rate, the sim at its tick rate). Read-only with respect to the sim.
##
## Scaling to big armies (see render_settings.gd for the budgets):
##  * unit LOD: only near, on-screen units within the animated budget pose
##    every frame; the next band poses at half rate; far units freeze and are
##    drawn as instanced statues (one MultiMesh per unit type and team);
##    off-screen units stop processing. Shadows are capped to near units.
##  * selection rings are one MultiMesh per ring colour, not a mesh per unit.
##  * buffers are reused, so a steady frame allocates nothing here.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const ModelFactory = preload("res://scripts/model_factory.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")
const PerfStats = preload("res://scripts/perf_stats.gd")
const Relation = preload("res://scripts/ui/lobby/relation_colors.gd")
const TransformFx = preload("res://scripts/models/transform_fx.gd")

## Unit LOD is re-ranked every this many frames (cheap enough, and LOD
## changes every few frames are not visible).
const LOD_EVERY := 4

const PLAYER_COLORS: Array[Color] = [Color("d8432b"), Color("7b4fd6"), Color("e0b02a"), Color("2fa5c9")]
const RING_OWN := Color("4dff5e")
const RING_ENEMY := Color("ff4a3a")
const RING_NEUTRAL := Color("ffd84a")
## Per-player colours chosen in the lobby (lobby_game.gd); empty = PLAYER_COLORS.
static var color_override: Array[Color] = []

## Terrain height at a world (x, z) point. Set by the game when a map with
## heights is loaded; flat ground (0) otherwise. Everything that places things
## on the ground (views, order lines, ghosts) goes through this one hook.
static var height_at: Callable = Callable()

var world: World
var local_player := 0
## Fog of war (FogView.shows): entities it rejects are hidden, unpickable
## and get no rings or bars. Unset = everything shows.
var shows: Callable = Callable()
## Ids hidden by fog this frame.
var _fogged: Dictionary = {}

## Turn rate for the facing interpolation (rad/s) and how fast it eases in.
## SC2 units snap round quickly but never pop: a capped, eased turn.
const TURN_RATE := 9.0
const TURN_EASE := 14.0
## desired_yaw: a tick's step counts as the walking direction when it is at
## least this fraction of the velocity, or MIN_STEP metres when standing.
const STEP_TRUST := 0.4
const MIN_STEP := 0.02

## id -> {"root": Node3D, "ring": MeshInstance3D, "height": float, "yaw": float}
var _views: Dictionary = {}
## Ids the sim reported dead this step: their models play a death instead of
## vanishing (combat_fx marks them from "died" events).
var _dying: Dictionary = {}
## Mutations this step: old id -> new id. The old model crumbles while the
## new one grows out of it (TransformFx) instead of popping.
var _mutating: Dictionary = {}
var _grow_in: Dictionary = {}
var _last_sync_usec := 0
## Unit types of the factions in this match, pre-built one per frame so the
## first spawn of a type does not hitch (null = not collected yet).
var _warm_queue: Variant = null
## id -> sim position before the last step.
var _prev: Dictionary = {}
## Reused per frame (no allocations in the steady state).
var _live: Dictionary = {}
var _selected: Dictionary = {}
## Ring colour -> MultiMeshInstance3D, and how many are used this frame.
var _rings: Dictionary = {}
var _ring_used: Dictionary = {}
static var _ring_mesh: TorusMesh
## LOD bookkeeping.
var _frame := 0
var _lod_order: Array = []          ## [distance, id] pairs, reused
var _statue_rigs: Array[Node3D] = []
## Statue mesh -> MultiMeshInstance3D, and instances used this frame.
var _statues: Dictionary = {}
var _statue_used: Dictionary = {}
## Team colour -> MultiMeshInstance3D of ground discs under units.
var _discs: Dictionary = {}
var _disc_used: Dictionary = {}
static var _disc_mesh: QuadMesh
const DiscShader := preload("res://assets/shaders/unit_disc.gdshader")


static func player_color(owner: int) -> Color:
	if owner >= 0 and owner < color_override.size():
		return color_override[owner]
	return PLAYER_COLORS[owner % PLAYER_COLORS.size()] if owner >= 0 else Color("c9b48a")


static func to_3d(p: Vector2i) -> Vector3:
	var x := Fixed.to_float(p.x)
	var z := Fixed.to_float(p.y)
	return Vector3(x, ground_y(x, z), z)


static func ground_y(x: float, z: float) -> float:
	return height_at.call(x, z) if height_at.is_valid() else 0.0


## Call right before world.step().
func snapshot() -> void:
	PerfStats.sim_begin()
	_prev.clear()
	for e in world.entities():
		_prev[e.id] = e.position


## `alpha` is the fraction of the way to the next tick; `selected` the ids to ring.
func sync(alpha: float, selected: Array[int]) -> void:
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_sync_usec) / 1e6, 0.0, 0.1) if _last_sync_usec > 0 else 0.0
	_last_sync_usec = now
	_live.clear()
	_selected.clear()
	_fogged.clear()
	for id in selected:
		_selected[id] = true
	for key in _ring_used:
		_ring_used[key] = 0
	for key in _disc_used:
		_disc_used[key] = 0
	var units := 0
	for e in world.entities():
		_live[e.id] = true
		var v: Dictionary = _views.get(e.id, {})
		if v.is_empty():
			v = _create(e)
			_views[e.id] = v
			if _grow_in.has(e.id):
				_grow_in.erase(e.id)
				TransformFx.grow_in(v["model"])
		elif v["type"] != e.type_id:
			_swap_model(e, v)
		var root: Node3D = v["root"]
		var prev: Vector2i = _prev.get(e.id, e.position)
		var target := to_3d(e.position)
		var from := to_3d(prev)
		root.position = from.lerp(target, alpha)
		if e.is_unit():
			units += 1
			_turn(e, v, root, from, target, dt)
			_sync_work(e, v)
		var fogged: bool = shows.is_valid() and not e.hidden and not shows.call(e)
		if fogged:
			_fogged[e.id] = true
		root.visible = not e.hidden and not fogged
		if _selected.has(e.id) and root.visible:
			_ring(v, root.position)
		# root.visible already folds in hidden and fog, so the disc never reveals a fogged unit.
		if e.is_unit() and root.visible and not v.get("air", false):
			_disc(v, root.position, player_color(e.owner))
		if e.id == hovered and root.visible:
			_ring(v, root.position, hover_color)
		elif not highlight_ids.is_empty() and root.visible and highlight_ids.has(e.id):
			_ring(v, root.position, highlight_color)
		if e.kind == Entity.Kind.RESOURCE:
			_show_depletion(e, v)
		elif e.kind == Entity.Kind.BUILDING:
			_sync_building(e, v["model"])
	for id: int in _views.keys():
		if not _live.has(id):
			_remove(id)
	_frame += 1
	if _frame % LOD_EVERY == 1:
		_update_lod()
	_draw_statues()
	_finish_rings()
	for c in _discs:
		(_discs[c] as MultiMeshInstance3D).multimesh.visible_instance_count = _disc_used[c]
	PerfStats.units = units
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


# --- unit LOD ---

## Ranks on-screen units by camera distance and gives each a LOD level and
## shadow setting (render_settings.lod_for / casts_shadow).
func _update_lod() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var p: Dictionary = RenderSettings.current
	_lod_order.clear()
	_statue_rigs.clear()
	var animated := 0
	for id: int in _views:
		var v: Dictionary = _views[id]
		var rig: Node3D = v.get("rig")
		if rig == null:
			continue
		var root: Node3D = v["root"]
		if cam == null:
			rig.call("set_lod", RenderSettings.Lod.FULL)
			continue
		if not root.visible or not _in_view(cam, root.position, v["radius"], v["height"]):
			rig.call("set_lod", RenderSettings.Lod.HIDDEN)
			continue
		_lod_order.append([cam.global_position.distance_to(root.position), id])
	_lod_order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for rank in _lod_order.size():
		var dist: float = _lod_order[rank][0]
		var v: Dictionary = _views[_lod_order[rank][1]]
		var rig: Node3D = v["rig"]
		var lod := RenderSettings.lod_for(dist, rank, true, p)
		if lod == RenderSettings.Lod.STATUE and (bool(v["air"]) or rig.call("statue_for_team") == null):
			lod = RenderSettings.Lod.HALF   # flyers (wings) and odd models keep posing
		rig.call("set_lod", lod)
		var mesh: GeometryInstance3D = rig.get("mesh")
		if mesh != null:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
					if RenderSettings.casts_shadow(dist, lod, p) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if lod == RenderSettings.Lod.STATUE:
			_statue_rigs.append(rig)
		else:
			animated += 1
	PerfStats.animated = animated
	PerfStats.statues = _statue_rigs.size()


## Generous frustum test: centre, top and the four footprint edges.
static func _in_view(cam: Camera3D, p: Vector3, r: float, h: float) -> bool:
	if cam.is_position_in_frustum(p) or cam.is_position_in_frustum(p + Vector3(0, h, 0)):
		return true
	for o in [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		if cam.is_position_in_frustum(p + o):
			return true
	return false


## Fills one MultiMesh per (unit type, team) with the frozen far units.
func _draw_statues() -> void:
	for key in _statue_used:
		_statue_used[key] = 0
	for rig in _statue_rigs:
		if not is_instance_valid(rig) or rig.get("lod") != RenderSettings.Lod.STATUE or not rig.is_visible_in_tree():
			continue
		var mesh: ArrayMesh = rig.call("statue_for_team")
		var mmi: MultiMeshInstance3D = _statues.get(mesh)
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			mmi.name = "Statues"
			mmi.set_meta("statues", true)
			mmi.multimesh = MultiMesh.new()
			mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			mmi.multimesh.mesh = mesh
			add_child(mmi)
			_statues[mesh] = mmi
			_statue_used[mesh] = 0
		var n: int = _statue_used[mesh]
		var mm := mmi.multimesh
		_ensure_capacity(mm, n + 1)
		mm.set_instance_transform(n, rig.global_transform)
		_statue_used[mesh] = n + 1
	var shadows: bool = RenderSettings.current.far_shadows
	for mesh in _statues:
		var mmi: MultiMeshInstance3D = _statues[mesh]
		mmi.multimesh.visible_instance_count = _statue_used[mesh]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- selection rings (batched) ---

## Hovered entity (game.gd) and its highlight colour: drawn as one more
## batched ring, green / red / creep-difficulty / resource colour.
var hovered := -1
var hover_color := Color.WHITE
## Entities to ring as valid targets of the armed mode (e.g. mutation
## buildings while picking where a worker should mutate).
var highlight_ids: Array[int] = []
var highlight_color := Color.WHITE


func _ring(v: Dictionary, at: Vector3, color: Color = v["ring_color"]) -> void:
	var mmi: MultiMeshInstance3D = _rings.get(color)
	if mmi == null:
		mmi = _make_ring_batch(color)
		_rings[color] = mmi
		_ring_used[color] = 0
	var n: int = _ring_used[color]
	var mm := mmi.multimesh
	_ensure_capacity(mm, n + 1)
	var r: float = maxf(v["radius"], 0.35) * 1.15
	mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(r, r * 0.15, r)), at + Vector3(0, 0.04, 0)))
	_ring_used[color] = n + 1


## Grows a MultiMesh without losing the instances already written this frame
## (changing instance_count clears the buffer). Allocates only when growing.
static func _ensure_capacity(mm: MultiMesh, needed: int) -> void:
	if needed <= mm.instance_count:
		return
	var old := mm.buffer
	mm.instance_count = maxi(16, maxi(needed, mm.instance_count * 2))
	if old.is_empty():
		return
	var grown := mm.buffer
	for i in old.size():
		grown[i] = old[i]
	mm.buffer = grown


## Contact disc under a ground unit: dark core plus a team-colour ring.
func _disc(v: Dictionary, at: Vector3, team: Color) -> void:
	var mmi: MultiMeshInstance3D = _discs.get(team)
	if mmi == null:
		if _disc_mesh == null:
			_disc_mesh = QuadMesh.new()
			_disc_mesh.orientation = PlaneMesh.FACE_Y
			_disc_mesh.size = Vector2.ONE
		mmi = MultiMeshInstance3D.new()
		mmi.name = "UnitDiscs"
		mmi.set_meta("discs", true)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.multimesh = MultiMesh.new()
		mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		mmi.multimesh.mesh = _disc_mesh
		mmi.multimesh.instance_count = 32
		mmi.multimesh.visible_instance_count = 0
		var mat := ShaderMaterial.new()
		mat.shader = DiscShader
		mat.set_shader_parameter("team", team)
		mmi.material_override = mat
		add_child(mmi)
		_discs[team] = mmi
		_disc_used[team] = 0
	var n: int = _disc_used[team]
	_ensure_capacity(mmi.multimesh, n + 1)
	var d: float = maxf(v["radius"], 0.35) * 2.3
	mmi.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(d, 1.0, d)), at + Vector3(0, 0.025, 0)))
	_disc_used[team] = n + 1


func _finish_rings() -> void:
	for color in _rings:
		(_rings[color] as MultiMeshInstance3D).multimesh.visible_instance_count = _ring_used[color]


func _make_ring_batch(color: Color) -> MultiMeshInstance3D:
	if _ring_mesh == null:
		# Unit radius 1 (scaled per unit), thin band.
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 1.0
		_ring_mesh.outer_radius = 1.12
		_ring_mesh.rings = 48
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Rings"
	mmi.set_meta("rings", true)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mmi.multimesh.mesh = _ring_mesh
	mmi.multimesh.instance_count = 16
	mmi.multimesh.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mmi.material_override = mat
	add_child(mmi)
	return mmi


## Work gestures and cargo from the worker's sim state (only on change):
## harvesting at a node -> gather_minerals / gather_food, standing in a
## build slot at a site under construction -> build; carry -> set_cargo.
func _sync_work(e: Entity, v: Dictionary) -> void:
	var rig: Node3D = v.get("rig")
	if rig == null or not rig.has_method("play_work"):
		return
	var kind := ""
	if e.order == Entity.Order.GATHER and e.gather_phase == Entity.GatherPhase.HARVEST:
		var node := world.get_entity(e.target_id)
		kind = "gather_minerals" if node != null and node.resource_kind == "minerals" else "gather_food"
	elif e.order == Entity.Order.BUILD and int(e.get("build_slot")) >= 0:
		var site := world.get_entity(e.target_id)
		if site != null and site.constructing:
			kind = "build"
	if v.get("work", "") != kind:
		v["work"] = kind
		rig.call("play_work", kind)
	var cargo_key := "%s:%d" % [e.carry_resource, e.carry_amount]
	if v.get("cargo", "") != cargo_key:
		v["cargo"] = cargo_key
		rig.call("set_cargo", e.carry_resource, e.carry_amount)


## Construction stage and damage state from the sim. Models without the
## stage API just rise out of the ground.
func _sync_building(e: Entity, model: Node3D) -> void:
	var p := 1.0 if not e.constructing else float(e.build_progress) / maxi(e.build_total, 1)
	if not model.has_method("set_construction"):
		model.scale = Vector3(1.0, 0.2 + 0.8 * p, 1.0)
		return
	model.call("set_construction", p)
	if model.has_method("set_working"):
		var busy: bool = not e.production.is_empty()
		if not busy and world.has_method("mutations_in"):
			busy = not world.mutations_in(e.id).is_empty()
		model.call("set_working", busy)
	var bd = world.data.buildings.get(e.type_id)
	if bd != null and bd.hp > 0 and not e.constructing:
		model.call("set_damage", 1.0 - clampf(float(e.hp) / bd.hp, 0.0, 1.0))


## Facing from sim state: the sim's own facing when it exposes one, else the
## movement direction of the last tick, else toward the attack target. The
## model turns toward it at a capped rate, so path corners and retargets
## read as turns, not pops.
func _turn(e: Entity, v: Dictionary, root: Node3D, from: Vector3, target: Vector3, dt: float) -> void:
	var want: Variant = desired_yaw(e, from, target, root.position)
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


## The yaw a unit should face (models face -Z), or null to hold the last one:
## 1. moving: the direction it actually moves on screen (this tick's step),
##    so the body always walks head first, never crabwise. The sim's
##    collision pass and terrain push-out move units without touching
##    `velocity`, so in a crowd velocity can point 90 degrees off the real
##    motion (the user's askew screenshot); velocity is only the fallback
##    when the step is too small to trust;
## 2. attacking or casting: toward the target;
## 3. otherwise the sim's facing (it keeps turning a standing unit).
func desired_yaw(e: Entity, from: Vector3, target: Vector3, at: Vector3) -> Variant:
	var step := Vector2(target.x - from.x, target.z - from.z)
	var vel: Variant = e.get("velocity")
	var moving: bool = vel is Vector2i and (vel as Vector2i) != Vector2i.ZERO
	var vel_len := Vector2(vel).length() / Fixed.SCALE if moving else 0.0
	# A real walk step: a good fraction of the sim's speed, or clearly moving
	# while velocity is zero (pushed along a wall, tunnel exit, knockback).
	if step.length() >= maxf(vel_len * STEP_TRUST, MIN_STEP):
		return dir_to_yaw(step)
	if moving:
		return dir_to_yaw(Vector2(vel))
	var tid := e.attack_target if e.attack_target >= 0 else (e.target_id if e.order == Entity.Order.CAST else -1)
	var t: Entity = world.get_entity(tid) if tid >= 0 else null
	if t != null:
		var tp := to_3d(t.position)
		if Vector2(tp.x - at.x, tp.z - at.z).length_squared() > 0.0001:
			return dir_to_yaw(Vector2(tp.x - at.x, tp.z - at.z))
	elif e.order == Entity.Order.CAST and e.target_id < 0:
		var gp := to_3d(e.target_pos)
		if Vector2(gp.x - at.x, gp.z - at.z).length_squared() > 0.0001:
			return dir_to_yaw(Vector2(gp.x - at.x, gp.z - at.z))
	return sim_facing(e)


## Model yaw (rotation.y) that points a -Z-forward model along the sim
## direction `d` (sim x -> 3D x, sim y -> 3D z).
static func dir_to_yaw(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


## The sim's facing for `e` as a model yaw, or null when the sim has none.
## The sim stores facing in 1/Fixed.ANGLE_FULL turns, 0 = +x, a quarter turn
## = +y (client +z). (A float facing is read as radians, a vector as a
## direction.)
static func sim_facing(e: Entity) -> Variant:
	var f: Variant = e.get("facing")
	var dir := Vector2.ZERO
	if f is float:
		dir = Vector2(cos(f), sin(f))
	elif f is int:
		var a: float = Fixed.angle_to_radians(f)
		dir = Vector2(cos(a), sin(a))
	elif f is Vector2 or f is Vector2i:
		dir = Vector2(f)
	if dir.length_squared() < 1e-6:
		return null
	return dir_to_yaw(dir)


## Marks a mutation this step (call before the next sync()): from_id's model
## fades out, to_id's grows in.
func mark_mutation(from_id: int, to_id: int) -> void:
	_mutating[from_id] = to_id
	_grow_in[to_id] = true


## Marks an entity as killed this step (call before the next sync()).
func mark_dying(id: int) -> void:
	_dying[id] = true


func _remove(id: int) -> void:
	var v: Dictionary = _views[id]
	_views.erase(id)
	var root: Node3D = v["root"]
	if _mutating.has(id):
		_mutating.erase(id)
		root.name = "Mutating_%d" % id
		TransformFx.fade_out(root)
		return
	if not _dying.has(id):
		root.queue_free()
		return
	_dying.erase(id)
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
	if v.is_empty() or _fogged.has(id):
		return null
	return (v["root"] as Node3D).position + Vector3(0, v["height"] + 0.35, 0)


func model_of(id: int) -> Node3D:
	var v: Dictionary = _views.get(id, {})
	return v.get("model") if not v.is_empty() else null


## Null for entities hidden by fog, so picking and overlays skip them.
func interpolated_position(id: int) -> Variant:
	var v: Dictionary = _views.get(id, {})
	return (v["root"] as Node3D).position if not v.is_empty() and not _fogged.has(id) else null


## Hidden by fog of war this frame.
func is_fogged(id: int) -> bool:
	return _fogged.has(id)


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
			# Flyers and hover units (low flyers on the ground layer) are lifted.
			if ud.flight_height > 0:
				hover = Fixed.to_float(ud.flight_height)
		Entity.Kind.BUILDING:
			category = ModelFactory.Category.BUILDING
	var model := ModelFactory.create(e.type_id, category, player_color(e.owner), radius, worker, hover, species_of(e.owner))
	root.add_child(model)
	add_child(root)
	var anim := animated_model(model)
	var rig: Node3D = anim if anim != null and anim.has_method("set_lod") else null
	return {"root": root, "model": model, "height": ModelFactory.model_height(model), "radius": radius,
		"ring_color": _ring_color(e), "rig": rig, "air": hover > 0.0, "type": e.type_id}


## The entity changed type in place (a hero evolving to its hybrid/apex
## form): build the new model and play the transformation.
func _swap_model(e: Entity, v: Dictionary) -> void:
	var old: Node3D = v["model"]
	var fresh := _create(e)
	var new_root: Node3D = fresh["root"]
	var new_model: Node3D = fresh["model"]
	new_root.remove_child(new_model)
	new_root.queue_free()
	(v["root"] as Node3D).add_child(new_model)
	v["model"] = new_model
	v["rig"] = fresh["rig"]
	v["height"] = fresh["height"]
	v["radius"] = fresh["radius"]
	v["type"] = e.type_id
	old.name = "Evolving"
	TransformFx.play(old, new_model)


## The owner's species ("" = base faction), from the game's per-player
## species picks (game.gd `species`); red ants build in scorched clay.
func species_of(owner: int) -> String:
	var sp: Variant = get_parent().get("species") if get_parent() != null else null
	if sp is Array and owner >= 0 and owner < (sp as Array).size():
		return str(sp[owner])
	return ""


func _ring_color(e: Entity) -> Color:
	return Relation.ring(world, local_player, e.owner)
