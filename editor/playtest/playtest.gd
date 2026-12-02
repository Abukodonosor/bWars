## Test match launched by the editor's "Play from here": the real sim on the
## edited map, you as player 1 against the combat bot (sim/ai) as player 2.
##
##   godot --path client res://editor/playtest/playtest.tscn -- --map=<file> [--you=ants] [--ai=spiders]
##        [--focus=x,y] [--sandbox] [--seed=N] [--autoplay=SECONDS --shot=<png>]
##        [--difficulty=medium] [--personality=balanced]
##
## Like the client, this scene only reads sim state and issues Commands.
## Once the game client accepts --map, the editor can launch it instead with
## the same arguments.
extends "playtest_base.gd"


func _ready() -> void:
	_parse_args()
	_build_scene()
	_build_hud()
	var err := _start_match()
	if not err.is_empty():
		_show_message(err, 30.0)
		push_error(err)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		var k := kv[0]
		if not opts.has(k):
			continue
		if kv.size() == 1:
			opts[k] = true
		elif opts[k] is int:
			opts[k] = kv[1].to_int()
		elif opts[k] is float:
			opts[k] = kv[1].to_float()
		else:
			opts[k] = kv[1]
	if str(opts["map"]).is_empty():
		opts["map"] = RepoPaths.path("maps/twin_hollows.json")


func _start_match() -> String:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	if not data.is_valid():
		return "Game data has errors: %s" % data.errors[0]
	map = MapData.load_file(opts["map"])
	if not map.is_valid():
		return "Map has errors: %s" % map.errors[0]
	world = World.new(data, int(opts["seed"]), maxi(map.players, 2))
	var factions := {LOCAL: str(opts["you"]), AI_PLAYER: str(opts["ai"])}
	var starts := MapSetup.read_faction_starts(DataLoader.default_data_dir())
	var res := MapSetup.populate(world, map, factions, starts)
	for e: String in res["errors"]:
		push_warning(e)
	if bool(opts["sandbox"]):
		add_sandbox_buildings(world, map, factions)
	_terrain.set_map(map)
	_rig.bounds = Rect2(Vector2.ZERO, map.world_size())
	_minimap.set_map(map)
	for d in map.doodads:
		var v := Visuals.make_doodad(str(d["doodad"]), float(d.get("scale", 1.0)))
		v.position = Vector3(d["x"], map.height_at(Vector2(d["x"], d["y"])), d["y"])
		v.rotation.y = -deg_to_rad(float(d.get("facing", 0.0)))
		add_child(v)
	var mine := _start_of(LOCAL)
	ai = make_bot(world, map, AI_PLAYER, LOCAL, str(opts["difficulty"]), str(opts["personality"]), str(opts["ai"]), "",
		int(opts["seed"]))
	if bool(opts["spectate"]):
		_local_ai = make_bot(world, map, LOCAL, AI_PLAYER, str(opts["difficulty"]), str(opts["personality"]),
			str(opts["you"]), "", int(opts["seed"]))
	var focus := mine
	if not str(opts["focus"]).is_empty():
		var parts := str(opts["focus"]).split(",")
		if parts.size() == 2:
			focus = Vector2(parts[0].to_float(), parts[1].to_float())
	_rig.focus(Vector3(focus.x, 0, focus.y))
	_rig.set_distance(34.0)
	_show_message("%s vs AI (%s) on %s. Right-click to gather, move or mutate. Esc returns to the editor." % [
		str(opts["you"]).capitalize(), str(opts["ai"]).capitalize(), map.name], 8.0)
	return ""


# --- Loop ---

func _process(delta: float) -> void:
	if world == null:
		return
	_accum += delta
	var steps := 0
	while _accum >= TICK_SECONDS and steps < 5:
		_step()
		_accum -= TICK_SECONDS
		steps += 1
	if steps == 5:
		_accum = 0.0
	_sync(_accum / TICK_SECONDS)
	_update_hud(delta)
	_elapsed += delta
	if float(opts["autoplay"]) > 0.0 and _elapsed >= float(opts["autoplay"]):
		_autoplay_finish()


func _step() -> void:
	_prev_pos.clear()
	for e in world.entities():
		_prev_pos[e.id] = e.position
	ai.think()
	if _local_ai != null:
		_local_ai.think()
	world.step()
	for ev in world.events:
		match ev["type"]:
			"mutated":
				var e := world.get_entity(ev["to_id"])
				if e != null and e.owner == LOCAL:
					_show_message("Mutation complete: %s" % world.data.units[e.type_id].id, 3.0)
			"rejected":
				if str(ev.get("command", "")).contains("p%d" % LOCAL) or str(ev.get("command", "")).begins_with("mutate"):
					_show_message("Can't: %s" % ev["reason"], 2.5)


func _to3(p: Vector2i) -> Vector3:
	var v := Vector2(Fixed.to_float(p.x), Fixed.to_float(p.y))
	return Vector3(v.x, map.height_at(v), v.y)


func _sync(alpha: float) -> void:
	var live := {}
	for e in world.entities():
		live[e.id] = true
		var v: Node3D = _visuals.get(e.id)
		if v == null:
			v = _make_visual(e)
			_visuals[e.id] = v
			_entity_root.add_child(v)
		var prev: Vector2i = _prev_pos.get(e.id, e.position)
		var a := _to3(prev)
		var b := _to3(e.position)
		v.position = a.lerp(b, alpha)
		if e.kind == Entity.Kind.UNIT and a.distance_squared_to(b) > 0.0001:
			v.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
		v.visible = not e.hidden
		var ring := v.get_node_or_null("Selection")
		if ring != null:
			ring.visible = _selected.has(e.id)
	for id: int in _visuals.keys():
		if not live.has(id):
			_visuals[id].queue_free()
			_visuals.erase(id)
	_selected = _selected.filter(func(id: int) -> bool: return live.has(id) and not world.get_entity(id).hidden)


func _make_visual(e: Entity) -> Node3D:
	var r := Fixed.to_float(e.radius)
	var v: Node3D
	match e.kind:
		Entity.Kind.UNIT:
			var def: GameData.UnitDef = world.data.units[e.type_id]
			v = Visuals.make_unit(r * 1.6, ETheme.player_color(e.owner), false, def.has_tag(GameData.TAG_WORKER))
		Entity.Kind.BUILDING:
			var bdef: GameData.BuildingDef = world.data.buildings[e.type_id]
			v = Visuals.make_building(r, ETheme.player_color(e.owner), bdef.tags)
		_:
			v = Visuals.make_resource(e.resource_kind, e.resource_amount)
	var ring := Visuals.make_selection(r * (1.6 if e.kind == Entity.Kind.UNIT else 1.0))
	ring.visible = false
	v.add_child(ring)
	return v


# --- Input (mirrors the client: select, right-click smart command) ---

func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().quit()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_start = mb.position
				_dragging = true
			elif _dragging:
				_dragging = false
				_box.visible = false
				_finish_selection(mb.position, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_smart_command(mb.position)
	elif event is InputEventMouseMotion and _dragging:
		var rect := Rect2(_drag_start, event.position - _drag_start).abs()
		_box.visible = rect.size.length() > DRAG_THRESHOLD
		_box.position = rect.position
		_box.size = rect.size


func _finish_selection(release: Vector2, additive: bool) -> void:
	if not additive:
		_selected.clear()
	var rect := Rect2(_drag_start, release - _drag_start).abs()
	var cam := _rig.camera
	if rect.size.length() > DRAG_THRESHOLD:
		for e in world.entities():
			if e.is_unit() and e.owner == LOCAL and not e.hidden and not cam.is_position_behind(_to3(e.position)) \
					and rect.has_point(cam.unproject_position(_to3(e.position))):
				_selected.append(e.id)
		return
	var hit := _entity_at(release)
	if hit != null and hit.is_unit() and hit.owner == LOCAL and not _selected.has(hit.id):
		_selected.append(hit.id)


func _smart_command(screen: Vector2) -> void:
	if _selected.is_empty():
		return
	var ground: Variant = _rig.screen_to_ground(screen)
	if ground == null:
		return
	var target := _entity_at(screen)
	var movers: Array[int] = []
	var gatherers: Array[int] = []
	for id in _selected:
		var u := world.get_entity(id)
		var def: GameData.UnitDef = world.data.units[u.type_id]
		if target != null and target.kind == Entity.Kind.RESOURCE and def.can_gather(target.resource_kind):
			gatherers.append(id)
		elif target != null and target.kind == Entity.Kind.BUILDING and target.owner == LOCAL \
				and world.data.find_mutation(u.type_id, target.type_id) != null:
			world.issue(Command.mutate(world.tick, LOCAL, id, target.id))
		else:
			movers.append(id)
	if not gatherers.is_empty():
		world.issue(Command.gather(world.tick, LOCAL, gatherers, target.id))
	if not movers.is_empty():
		world.issue(Command.move(world.tick, LOCAL, movers, Vector2i(Fixed.from_float(ground.x), Fixed.from_float(ground.z))))


func _entity_at(screen: Vector2) -> Entity:
	var ground: Variant = _rig.screen_to_ground(screen)
	if ground == null:
		return null
	var p := Vector2(ground.x, ground.z)
	var best: Entity = null
	var best_d := INF
	for e in world.entities():
		if e.hidden:
			continue
		var d := p.distance_to(Vector2(Fixed.to_float(e.position.x), Fixed.to_float(e.position.y)))
		if d <= Fixed.to_float(e.radius) + 0.8 and d < best_d:
			best = e
			best_d = d
	return best



## --autoplay: let the AI and the sim run unattended, then save a screenshot
## and quit. Used by the screenshot tour and as a smoke test.
func _autoplay_finish() -> void:
	opts["autoplay"] = 0.0
	if not str(opts["shot"]).is_empty():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(opts["shot"])
		print("saved ", opts["shot"])
	print("autoplay done at tick %d, ai: %s" % [world.tick, ai.last_action])
	get_tree().quit()
