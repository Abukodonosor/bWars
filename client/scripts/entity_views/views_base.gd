## State, colours, ground helpers, unit LOD, statues and batched selection
## rings for entity_views.gd.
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


static func player_color(owner_id: int) -> Color:
	if owner_id >= 0 and owner_id < color_override.size():
		return color_override[owner_id]
	return PLAYER_COLORS[owner_id % PLAYER_COLORS.size()] if owner_id >= 0 else Color("c9b48a")


static func to_3d(p: Vector2i) -> Vector3:
	var x := Fixed.to_float(p.x)
	var z := Fixed.to_float(p.y)
	return Vector3(x, ground_y(x, z), z)


static func ground_y(x: float, z: float) -> float:
	return height_at.call(x, z) if height_at.is_valid() else 0.0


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
