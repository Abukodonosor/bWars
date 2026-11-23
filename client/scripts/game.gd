## Owns the sim World, steps it at the fixed tick rate, and mirrors its state
## into placeholder 3D primitives. Input becomes Commands; this script never
## writes to sim entities (architecture rule: client reads, sim decides).
extends Node3D

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")

const FIXTURE_DIR := "res://sim/tests/fixtures"
const MATCH_SEED := 1
const TICK_SECONDS := 1.0 / Fixed.TICK_RATE
const PLAYER_COLORS: Array[Color] = [Color(0.85, 0.2, 0.15), Color(0.95, 0.75, 0.15)]
const RESOURCE_COLORS := {"food": Color(0.35, 0.8, 0.25), "minerals": Color(0.3, 0.6, 0.95)}
const LOCAL_PLAYER := 0
## Drag distance (px) before a left click becomes a box select.
const DRAG_THRESHOLD := 6.0

var world: World
var _accumulator := 0.0
## Entity id -> Node3D visual.
var _visuals: Dictionary = {}
## Entity id -> sim position before the last step, for render interpolation.
var _prev_pos: Dictionary = {}
var _selected: Array[int] = []
var _drag_start := Vector2.ZERO
var _dragging := false
var _data_source := ""
var _message := ""
var _message_time := 0.0

@onready var camera_rig: Node3D = $CameraRig
@onready var entity_root: Node3D = $Entities
@onready var info_label: Label = $HUD/Info
@onready var selection_box: ColorRect = $HUD/SelectionBox


func _ready() -> void:
	var data := _load_data()
	world = World.new(data, MATCH_SEED, 2)
	var start := _setup_demo_match()
	camera_rig.focus(start)


func _process(delta: float) -> void:
	_accumulator += delta
	# Cap catch-up so a long hitch does not freeze the game simulating backlog.
	var steps := 0
	while _accumulator >= TICK_SECONDS and steps < 5:
		_step_sim()
		_accumulator -= TICK_SECONDS
		steps += 1
	if steps == 5:
		_accumulator = 0.0
	_sync_visuals(_accumulator / TICK_SECONDS)
	_update_hud(delta)


# --- Data and match setup ---

## Prefers the shared data/ folder; falls back to the test fixtures when it is
## missing, invalid, or lacks what the demo needs (data/ is still being built).
func _load_data() -> GameData:
	var dir := DataLoader.default_data_dir()
	var data := DataLoader.load_dir(dir)
	if data.is_valid() and not _demo_defs(data).is_empty():
		_data_source = dir
		return data
	if not data.is_valid():
		print("[game] data/ not usable (%d errors), first: %s" % [data.errors.size(),
			data.errors[0] if data.errors.size() > 0 else "-"])
	else:
		print("[game] data/ has no worker + dropoff + mutation building set yet")
	_data_source = FIXTURE_DIR
	return DataLoader.load_dir(ProjectSettings.globalize_path(FIXTURE_DIR))


## Picks a worker, its faction's drop-off building, and a building that mutates
## the worker, straight from data, so the demo works with any faction pack.
func _demo_defs(data: GameData) -> Dictionary:
	var mutation_ids := data.mutations.keys()
	mutation_ids.sort()
	var building_ids := data.buildings.keys()
	building_ids.sort()
	for mid: String in mutation_ids:
		var m: GameData.MutationDef = data.mutations[mid]
		var worker: GameData.UnitDef = data.units.get(m.from_unit)
		if worker == null or not worker.has_tag(GameData.TAG_WORKER):
			continue
		for bid: String in building_ids:
			var b: GameData.BuildingDef = data.buildings[bid]
			if b.is_dropoff() and b.faction == worker.faction:
				return {"worker": worker.id, "dropoff": b.id, "mutator": m.building}
	return {}


## Two mirrored bases. Returns the local player's base position (3D).
func _setup_demo_match() -> Vector3:
	var defs := _demo_defs(world.data)
	var bases: Array[Vector2] = [Vector2(-20, -12), Vector2(20, 12)]
	for p in 2:
		var o := bases[p]
		world.spawn_building(defs["dropoff"], p, _fp(o))
		world.spawn_building(defs["mutator"], p, _fp(o + Vector2(9, 0)))
		for i in 5:
			world.spawn_unit(defs["worker"], p, _fp(o + Vector2(-4 + i * 2, 5)))
		world.spawn_resource("food", 1000, _fp(o + Vector2(-9, 10)))
		world.spawn_resource("minerals", 1000, _fp(o + Vector2(7, 11)))
		world.add_resources(p, {"food": 200, "minerals": 100})
	return Vector3(bases[LOCAL_PLAYER].x, 0, bases[LOCAL_PLAYER].y + 4)


static func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))


static func _to_3d(p: Vector2i) -> Vector3:
	return Vector3(Fixed.to_float(p.x), 0.0, Fixed.to_float(p.y))


# --- Sim stepping ---

func _step_sim() -> void:
	_prev_pos.clear()
	for e in world.entities():
		_prev_pos[e.id] = e.position
	world.step()
	for ev in world.events:
		match ev["type"]:
			"rejected":
				_show_message("Rejected: %s" % ev["reason"])
			"mutated":
				_show_message("Mutation complete: %s" % ev["mutation"])


# --- Rendering ---

func _sync_visuals(alpha: float) -> void:
	var live := {}
	for e in world.entities():
		live[e.id] = true
		var v: Node3D = _visuals.get(e.id)
		if v == null:
			v = _make_visual(e)
			_visuals[e.id] = v
			entity_root.add_child(v)
		var prev: Vector2i = _prev_pos.get(e.id, e.position)
		v.position = _to_3d(prev).lerp(_to_3d(e.position), alpha)
		v.visible = not e.hidden
		v.get_node("Ring").visible = _selected.has(e.id)
		if e.kind == Entity.Kind.RESOURCE:
			# Shrink nodes as they deplete so progress is visible at a glance.
			var s := 0.4 + 0.6 * clampf(e.resource_amount / 1000.0, 0.0, 1.0)
			v.get_node("Body").scale = Vector3(s, s, s)
	for id: int in _visuals.keys():
		if not live.has(id):
			_visuals[id].queue_free()
			_visuals.erase(id)
	var still_selected: Array[int] = []
	for id in _selected:
		if live.has(id) and not world.get_entity(id).hidden:
			still_selected.append(id)
	_selected = still_selected


func _make_visual(e: Entity) -> Node3D:
	var root := Node3D.new()
	root.name = "E%d" % e.id
	var r := Fixed.to_float(e.radius)
	var body := MeshInstance3D.new()
	body.name = "Body"
	var color := Color.WHITE
	match e.kind:
		Entity.Kind.UNIT:
			var def: GameData.UnitDef = world.data.units[e.type_id]
			var cap := CapsuleMesh.new()
			var worker := def.has_tag(GameData.TAG_WORKER)
			cap.radius = r
			cap.height = maxf(r * (2.4 if worker else 3.6), r * 2.0)
			body.mesh = cap
			body.position.y = cap.height / 2.0
			color = PLAYER_COLORS[e.owner].lightened(0.25) if worker else PLAYER_COLORS[e.owner].darkened(0.3)
		Entity.Kind.BUILDING:
			var box := BoxMesh.new()
			var h := r * 1.2
			box.size = Vector3(r * 1.6, h, r * 1.6)
			body.mesh = box
			body.position.y = h / 2.0
			var def: GameData.BuildingDef = world.data.buildings[e.type_id]
			color = PLAYER_COLORS[e.owner].darkened(0.1 if def.is_dropoff() else 0.45)
		Entity.Kind.RESOURCE:
			var sphere := SphereMesh.new()
			sphere.radius = r
			sphere.height = r * 1.4
			body.mesh = sphere
			body.position.y = r * 0.5
			color = RESOURCE_COLORS.get(e.resource_kind, Color.GRAY)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	body.material_override = mat
	root.add_child(body)

	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = r + 0.1
	torus.outer_radius = r + 0.25
	ring.mesh = torus
	ring.position.y = 0.05
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.3, 1.0, 0.4)
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = ring_mat
	ring.visible = false
	root.add_child(ring)
	return root


# --- Input -> Commands ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_start = mb.position
				_dragging = true
			elif _dragging:
				_dragging = false
				selection_box.visible = false
				_finish_selection(mb.position, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_issue_smart_command(mb.position)
	elif event is InputEventMouseMotion and _dragging:
		var rect := Rect2(_drag_start, event.position - _drag_start).abs()
		selection_box.visible = rect.size.length() > DRAG_THRESHOLD
		selection_box.position = rect.position
		selection_box.size = rect.size


func _finish_selection(release_pos: Vector2, additive: bool) -> void:
	if not additive:
		_selected.clear()
	var rect := Rect2(_drag_start, release_pos - _drag_start).abs()
	var cam: Camera3D = camera_rig.camera
	if rect.size.length() > DRAG_THRESHOLD:
		for e in world.entities():
			if _selectable(e) and not cam.is_position_behind(_to_3d(e.position)) \
					and rect.has_point(cam.unproject_position(_to_3d(e.position))):
				_add_selection(e.id)
		return
	var hit := _entity_at(release_pos)
	if hit != null and _selectable(hit):
		_add_selection(hit.id)


func _selectable(e: Entity) -> bool:
	return e.is_unit() and e.owner == LOCAL_PLAYER and not e.hidden


func _add_selection(id: int) -> void:
	if not _selected.has(id):
		_selected.append(id)


## Right click: gather from a resource, mutate in an own building that offers
## a mutation for the unit, otherwise move. Decided per unit so a mixed
## selection does the sensible thing for each member.
func _issue_smart_command(screen_pos: Vector2) -> void:
	if _selected.is_empty():
		return
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if ground == null:
		return
	var target := _entity_at(screen_pos)
	var movers: Array[int] = []
	var gatherers: Array[int] = []
	for id in _selected:
		var u := world.get_entity(id)
		var def: GameData.UnitDef = world.data.units[u.type_id]
		if target != null and target.kind == Entity.Kind.RESOURCE and def.can_gather(target.resource_kind):
			gatherers.append(id)
		elif target != null and target.kind == Entity.Kind.BUILDING and target.owner == LOCAL_PLAYER \
				and world.data.find_mutation(u.type_id, target.type_id) != null:
			world.issue(Command.mutate(world.tick, LOCAL_PLAYER, id, target.id))
		else:
			movers.append(id)
	if not gatherers.is_empty():
		world.issue(Command.gather(world.tick, LOCAL_PLAYER, gatherers, target.id))
	if not movers.is_empty():
		world.issue(Command.move(world.tick, LOCAL_PLAYER, movers, _fp(Vector2(ground.x, ground.z))))


## Closest visible entity whose footprint contains the ground point under the
## cursor (with a little slack so small units are clickable).
func _entity_at(screen_pos: Vector2) -> Entity:
	var ground: Variant = camera_rig.screen_to_ground(screen_pos)
	if ground == null:
		return null
	var p := Vector2(ground.x, ground.z)
	var best: Entity = null
	var best_d := INF
	for e in world.entities():
		if e.hidden:
			continue
		var d := p.distance_to(Vector2(Fixed.to_float(e.position.x), Fixed.to_float(e.position.y)))
		if d <= Fixed.to_float(e.radius) + 0.6 and d < best_d:
			best = e
			best_d = d
	return best


# --- HUD ---

func _show_message(text: String) -> void:
	_message = text
	_message_time = 3.0


func _update_hud(delta: float) -> void:
	_message_time = maxf(0.0, _message_time - delta)
	var res: Dictionary = world.players[LOCAL_PLAYER]
	var lines: Array[String] = [
		"Food %d   Minerals %d   |   tick %d   |   selected %d" % [res.get("food", 0), res.get("minerals", 0), world.tick, _selected.size()],
		"WASD/arrows/screen edge: pan   wheel: zoom   LMB/drag: select   RMB: move / gather / mutate (on forge)",
		"data: %s" % _data_source,
	]
	if _message_time > 0.0:
		lines.append(_message)
	info_label.text = "\n".join(lines)
