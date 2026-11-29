## Per-frame work for game.gd: fixed-rate sim steps within a frame budget,
## view sync, hover, idle workers (notices and picks), depleted nodes and
## route marks.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Selection = preload("res://scripts/selection.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const RouteEdit = preload("res://scripts/route_edit.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const SkyCycle = preload("res://scripts/daynight/sky_cycle.gd")
const AbilityInput = preload("res://scripts/ability_input.gd")
const ResourceInfo = preload("res://scripts/resource_info.gd")
const IdleWorkers = preload("res://scripts/idle_workers.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const FogButton = preload("res://scripts/fog/fog_button.gd")
const HoverInfo = preload("res://scripts/hover_info.gd")

## Most sim time spent per rendered frame. If ticks take longer than this
## (a huge battle on a slow machine), game time slows down for a moment
## instead of the frame rate collapsing, like SC2 under load.
const SIM_FRAME_BUDGET_USEC := 8000
## Ticks of backlog kept when over budget; older backlog is dropped.
const MAX_BACKLOG_TICKS := 3
## Seconds between "Worker idle" notices (they are a nudge, not a nag).
const IDLE_NOTICE_GAP := 10.0

## The match (game.gd).
var g: Node3D

var _accumulator := 0.0
## Idle-worker button state: the last one picked (cycling), busy workers at
## the last check (to spot one that just finished), notice throttle.
var _idle_last := -1
var _idle_busy := {}
var _idle_check := 0.0
var _idle_notice_at := -100.0
var _hovered: Entity = null
## Node id -> resource kind, for the depletion notice once a node is gone.
var _node_kinds := {}
var sim_paused: bool:
	get: return g.sim_paused
var speed_mult: int:
	get: return g.speed_mult
var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
var tick_seconds: float:
	get: return g.tick_seconds
var targeting: String:
	get: return g.targeting
var placing: String:
	get: return g.placing
var _dragging: bool:
	get: return g.game_input._dragging
	set(value): g.game_input._dragging = value
var hover: Node3D:
	get: return g.hover
var target_rings: Node3D:
	get: return g.target_rings
var _last_hover_pos: Vector2:
	get: return g._last_hover_pos
	set(value): g._last_hover_pos = value
var _pointer: Vector2:
	get: return g._pointer
var camera_rig: Node3D:
	get: return g.camera_rig
var views: Node3D:
	get: return g.views
var hud: CanvasLayer:
	get: return g.hud
var order_lines: MeshInstance3D:
	get: return g.order_lines
var sky_cycle: SkyCycle:
	get: return g.sky_cycle
var ability_input: AbilityInput:
	get: return g.ability_input
var fog: FogView:
	get: return g.fog
var fog_button: FogButton:
	get: return g.fog_button


func _init(game: Node3D) -> void:
	g = game


func process(delta: float) -> void:
	# The match is decided (or the sandbox is paused): freeze the sim, keep rendering.
	if world.game_over or sim_paused:
		delta = 0.0
	if sim_paused:
		_accumulator = 0.0
	_accumulator += delta
	# Fixed-rate sim, decoupled from rendering: step whole ticks out of the
	# accumulator, but never spend more than the frame budget doing it.
	# The sandbox fast-forward shortens the real time per tick.
	var per_tick := tick_seconds / speed_mult
	var t0 := Time.get_ticks_usec()
	var steps := 0
	while _accumulator >= per_tick and steps < 5 * speed_mult:
		g.game_events._step_sim()
		_accumulator -= per_tick
		steps += 1
		if Time.get_ticks_usec() - t0 > SIM_FRAME_BUDGET_USEC * speed_mult:
			break
	_accumulator = minf(_accumulator, per_tick * MAX_BACKLOG_TICKS)
	selection.prune()
	camera_rig.selection_dragging = _dragging
	if _dragging:
		# The camera can scroll under a held box; keep its start corner pinned.
		g.game_input._update_drag_rect(g.get_viewport().get_mouse_position())
	views.sync(_accumulator / per_tick, selection.ids)
	sky_cycle.update(world, delta)
	target_rings.show_attack_targets(selection.ids)
	fog.update_ring(selection.primary_id(), views.interpolated_position(selection.primary_id()), delta)
	if fog_button != null:
		fog_button.refresh(fog.button_state())
	_idle_check -= delta
	if _idle_check <= 0.0:
		_idle_check = 0.25
		_update_idle_workers()
	_update_hover()
	# Routes shown: the selection's; with Shift also the hovered own unit
	# and every own building's rally route.
	var shown: Array[int] = selection.ids
	if hover.shift:
		shown = selection.ids.duplicate()
		if hover.kind == HoverInfo.Kind.FRIENDLY and _hovered != null and _hovered.is_unit() and not shown.has(_hovered.id):
			shown.append(_hovered.id)
		for e in world.entities():
			if e.kind == Entity.Kind.BUILDING and e.owner == Game.LOCAL_PLAYER and not e.rally_queue.is_empty() and not shown.has(e.id):
				shown.append(e.id)
	order_lines.selected = shown
	_update_route_marks(shown)
	if not placing.is_empty():
		g.game_orders._update_ghost(_pointer)


## Entity under the cursor for resource tooltips (re-picked when it moves).
func _update_hover() -> void:
	var p := _pointer
	if p != _last_hover_pos or Engine.get_process_frames() % 10 == 0:
		_last_hover_pos = p
		_hovered = null if hud.is_over_hud(p) else g.game_picking._entity_at(p)
	if _hovered != null and not _hovered.alive:
		_hovered = null
	var e := _hovered
	hud.health_bars.hovered = e.id if e != null else -1
	hud.health_bars.hover_pos = p
	var units := selection.is_commandable()
	var workers := false
	var can_attack := false
	if units:
		for id in selection.active_ids():
			var u := world.get_entity(id)
			if u == null or not u.is_unit() or u.owner != Game.LOCAL_PLAYER:
				continue
			workers = workers or world.data.units[u.type_id].gather_amount > 0
			can_attack = can_attack or (e != null and world.can_attack(u, e))
	hover.update(e, Input.is_key_pressed(KEY_SHIFT), units, workers, can_attack, targeting,
		ability_input.is_active(), not placing.is_empty(), g.get_process_delta_time())
	hud.health_bars.hover_color = hover.color
	hud.health_bars.hover_details = hover.details


## Button count, and a throttled "Worker idle" notice with a minimap ping
## when a worker has just finished a task.
func _update_idle_workers() -> void:
	var idle := IdleWorkers.list(world, Game.LOCAL_PLAYER)
	var worker_type := "ant_worker"
	if not idle.is_empty():
		worker_type = world.get_entity(idle[0]).type_id
	hud.idle_button.set_count(idle.size(), worker_type)
	var fresh := IdleWorkers.newly_idle(idle, _idle_busy)
	var now := Time.get_ticks_msec() / 1000.0
	if not fresh.is_empty() and now - _idle_notice_at >= IDLE_NOTICE_GAP and not world.game_over:
		_idle_notice_at = now
		hud.show_message("Worker idle", 2.5)
		hud.minimap.ping(g.game_picking._ground_under(world.get_entity(fresh[0])), Color("ffd34a"))
	_idle_busy.clear()
	for e in world.entities():
		if e.owner == Game.LOCAL_PLAYER and e.is_unit() and not IdleWorkers.is_idle(world, e, Game.LOCAL_PLAYER):
			_idle_busy[e.id] = true


## A node ran out: tell the player if it was theirs to mine (their workers
## were on it, or it lay near one of their drop-offs) and ping the minimap.
func _on_node_depleted(id: int) -> void:
	var node := world.get_entity(id)
	var at: Variant = views.interpolated_position(id)
	if at == null and node != null:
		at = EntityViews.to_3d(node.position)
	if at == null:
		return
	var kind: String = node.resource_kind if node != null else _node_kinds.get(id, "minerals")
	var mine := false
	for e in world.entities():
		if e.owner != Game.LOCAL_PLAYER:
			continue
		if e.is_unit() and e.order == Entity.Order.GATHER and e.target_id == id:
			mine = true
		elif e.kind == Entity.Kind.BUILDING and world.data.buildings[e.type_id].is_dropoff() \
				and EntityViews.to_3d(e.position).distance_to(at) < 25.0:
			mine = true
		if mine:
			break
	if not mine:
		return
	hud.show_message(ResourceInfo.depleted_message(kind), 4.0)
	hud.minimap.ping(at, Color("5cb8ff") if kind == "minerals" else Color("74d64e"))


## Numbered waypoint markers for every shown route (units and buildings,
## same code: route_edit.gd); drawn by the HUD overlay.
func _update_route_marks(ids: Array[int]) -> void:
	var marks: Array[Dictionary] = []
	for id in ids:
		var e := world.get_entity(id)
		if e == null or e.owner != Game.LOCAL_PLAYER:
			continue
		for p in RouteEdit.numbered(world, e):
			marks.append({"at": EntityViews.to_3d(p["pos"]), "n": p["n"], "id": id,
				"color": OrderPaths.COLORS.get(p["kind"], Color.WHITE)})
	hud.health_bars.route_marks = marks


## Selects the next idle worker (wrapping) and centres the camera on it.
func select_next_idle_worker() -> void:
	var idle := IdleWorkers.list(world, Game.LOCAL_PLAYER)
	var id := IdleWorkers.next_after(idle, _idle_last)
	if id < 0:
		return
	_idle_last = id
	selection.click(world.get_entity(id), false)
	camera_rig.focus(g.game_picking._ground_under(world.get_entity(id)))


func select_all_idle_workers() -> void:
	var idle := IdleWorkers.list(world, Game.LOCAL_PLAYER)
	if idle.is_empty():
		return
	var ents: Array[Entity] = []
	for id in idle:
		ents.append(world.get_entity(id))
	selection.box(ents, false)
	g.game_input._focus_on_selection()
