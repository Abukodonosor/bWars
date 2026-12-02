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
extends "res://scripts/entity_views/views_entities.gd"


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
