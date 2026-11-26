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
extends Node3D

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const TerrainRenderer = preload("res://editor/map/terrain_renderer.gd")
const Visuals = preload("res://editor/map/object_visuals.gd")
const EditorCamera = preload("res://editor/map/editor_camera.gd")
const Minimap = preload("res://editor/map/minimap.gd")
const Bot = preload("res://sim/ai/bot.gd")
const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")

const LOCAL := 0
const AI_PLAYER := 1
const TICK_SECONDS := 1.0 / Fixed.TICK_RATE
const DRAG_THRESHOLD := 6.0

var world: World
var map: MapData
var ai: Bot
## --spectate: an AI plays your side too (smoke tests, screenshots).
var _local_ai: Bot
var opts := {"map": "", "you": "ants", "ai": "spiders", "focus": "", "sandbox": false, "seed": 1, "autoplay": 0.0, "shot": "", "spectate": false,
	"difficulty": "medium", "personality": "balanced"}

var _terrain: TerrainRenderer
var _rig: EditorCamera
var _entity_root: Node3D
var _visuals: Dictionary = {}
var _prev_pos: Dictionary = {}
var _accum := 0.0
var _selected: Array[int] = []
var _drag_start := Vector2.ZERO
var _dragging := false
var _hud: Control
var _res_label: Label
var _info_label: Label
var _sel_label: Label
var _msg_label: Label
var _box: Panel
var _minimap: Minimap
var _msg_time := 0.0
var _elapsed := 0.0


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
		opts["map"] = ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path()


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


func _start_of(player: int) -> Vector2:
	return start_of(map, player)


## The combat bot for `player` (sim/ai/bot.gd), aimed at `enemy`'s start,
## with the map's heights for high ground. Shared with the game client.
static func make_bot(w: World, m: MapData, player: int, enemy: int, difficulty: String, personality: String,
		faction: String, species_id: String, seed_value: int) -> Bot:
	var theirs := start_of(m, enemy)
	return Bot.new(w, player, {"difficulty": difficulty, "personality": personality, "faction": faction,
		"species": species_id, "seed": seed_value,
		"enemy_start": Vector2i(Fixed.from_float(theirs.x), Fixed.from_float(theirs.y)),
		"height_at": func(v: Vector2) -> float: return m.height_at(v)})


static func start_of(m: MapData, player: int) -> Vector2:
	for s in m.start_locations:
		if int(s["player"]) == player:
			return Vector2(s["x"], s["y"])
	return m.world_size() / 2.0


## Test-only: the sim cannot construct buildings yet, so a sandbox match hands
## each side its tier-1 mutation buildings to exercise the mutation economy.
static func add_sandbox_buildings(world: World, map: MapData, factions: Dictionary) -> void:
	for player: int in factions:
		var origin := start_of(map, player)
		var toward := (map.world_size() / 2.0 - origin).normalized()
		var side := Vector2(-toward.y, toward.x)
		var i := 0
		var ids := world.data.buildings.keys()
		ids.sort()
		for bid: String in ids:
			var b: GameData.BuildingDef = world.data.buildings[bid]
			if b.faction != factions[player] or world.data.mutations_for_building(bid).is_empty():
				continue
			var p := origin - toward * 9.0 + side * ((i - 1.5) * 6.5)
			world.spawn_building(bid, player, Vector2i(Fixed.from_float(p.x), Fixed.from_float(p.y)))
			i += 1
			if i >= 4:
				break


# --- Scene ---

func _build_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0e0f11")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.68)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)
	_terrain = TerrainRenderer.new()
	add_child(_terrain)
	_entity_root = Node3D.new()
	add_child(_entity_root)
	_rig = EditorCamera.new()
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.current = true
	cam.far = 800.0
	_rig.add_child(cam)
	_rig.ground_ray = func(o: Vector3, d: Vector3) -> Variant: return _terrain.raycast(o, d)
	add_child(_rig)
	# In a match the camera behaves like the game's: edge panning on.
	_rig.edge_pan_enabled = true
	_rig.max_distance = 70.0


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = ETheme.build()
	layer.add_child(_hud)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", ETheme.box(Color(0.07, 0.075, 0.085, 0.88), 0, ETheme.BORDER, 0, 14, 6))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hud.add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	top.add_child(th)
	var tag := Label.new()
	tag.text = "TEST MATCH"
	tag.add_theme_color_override("font_color", ETheme.ACCENT)
	th.add_child(tag)
	_res_label = Label.new()
	th.add_child(_res_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(spacer)
	_info_label = Label.new()
	_info_label.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	th.add_child(_info_label)
	var back := Button.new()
	back.text = "Back to editor  (Esc)"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: get_tree().quit())
	th.add_child(back)
	var mm_panel := PanelContainer.new()
	mm_panel.add_theme_stylebox_override("panel", ETheme.box(Color(0.07, 0.075, 0.085, 0.9), 4, ETheme.BORDER, 1, 6, 6))
	mm_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	mm_panel.position = Vector2(12, -232)
	mm_panel.anchor_top = 1.0
	mm_panel.anchor_bottom = 1.0
	mm_panel.offset_top = -232
	mm_panel.offset_left = 12
	_hud.add_child(mm_panel)
	_minimap = Minimap.new()
	_minimap.custom_minimum_size = Vector2(210, 210)
	_minimap.view_rect = _camera_rect
	_minimap.dots_source = _minimap_dots
	_minimap.jump.connect(func(w: Vector2) -> void: _rig.focus(Vector3(w.x, 0, w.y)))
	mm_panel.add_child(_minimap)
	var sel_panel := PanelContainer.new()
	sel_panel.add_theme_stylebox_override("panel", ETheme.box(Color(0.07, 0.075, 0.085, 0.88), 4, ETheme.BORDER, 1, 12, 8))
	sel_panel.anchor_top = 1.0
	sel_panel.anchor_bottom = 1.0
	sel_panel.offset_left = 236
	sel_panel.offset_top = -96
	sel_panel.offset_right = 900
	sel_panel.offset_bottom = -12
	_hud.add_child(sel_panel)
	_sel_label = Label.new()
	_sel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sel_panel.add_child(_sel_label)
	_msg_label = Label.new()
	_msg_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_msg_label.offset_top = 54
	_msg_label.offset_left = -400
	_msg_label.offset_right = 400
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.add_theme_stylebox_override("normal", ETheme.box(Color(0.07, 0.075, 0.085, 0.8), 4, Color.TRANSPARENT, 0, 12, 6))
	_hud.add_child(_msg_label)
	_box = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.45, 1.0, 0.55, 0.12)
	sb.border_color = Color(0.5, 1.0, 0.6, 0.9)
	sb.set_border_width_all(1)
	_box.add_theme_stylebox_override("panel", sb)
	_box.visible = false
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_box)


func _camera_rect() -> Rect2:
	var vs := get_viewport().get_visible_rect().size
	var r := Rect2()
	var first := true
	for c: Vector2 in [Vector2.ZERO, Vector2(vs.x, 0), vs, Vector2(0, vs.y)]:
		var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(_rig.camera.project_ray_origin(c), _rig.camera.project_ray_normal(c))
		if hit != null:
			r = Rect2(Vector2(hit.x, hit.z), Vector2.ZERO) if first else r.expand(Vector2(hit.x, hit.z))
			first = false
	return r


func _minimap_dots() -> Array:
	var out: Array = []
	if world == null:
		return out
	for e in world.entities():
		if not e.alive or e.hidden:
			continue
		var p := Vector2(Fixed.to_float(e.position.x), Fixed.to_float(e.position.y))
		match e.kind:
			Entity.Kind.RESOURCE:
				out.append({"pos": p, "color": Visuals.MINERAL_COLOR if e.resource_kind == "minerals" else Visuals.FOOD_COLOR, "size": 2.5})
			Entity.Kind.BUILDING:
				out.append({"pos": p, "color": ETheme.player_color(e.owner), "size": 4.0})
			_:
				out.append({"pos": p, "color": ETheme.player_color(e.owner), "size": 1.8})
	return out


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


# --- HUD ---

func _show_message(text: String, seconds: float) -> void:
	_msg_label.text = text
	_msg_time = seconds


func _update_hud(delta: float) -> void:
	_msg_time = maxf(0.0, _msg_time - delta)
	_msg_label.visible = _msg_time > 0.0
	var res: Dictionary = world.players[LOCAL]
	var counts := _counts(LOCAL)
	_res_label.text = "Food %d    Minerals %d    ·    Workers %d    Army %d" % [res.get("food", 0), res.get("minerals", 0),
		counts[0], counts[1]]
	var secs := world.tick / Fixed.TICK_RATE
	var ai_counts := _counts(AI_PLAYER)
	_info_label.text = "%d:%02d   ·   AI: %d workers, %d army  ·  %s" % [secs / 60, secs % 60, ai_counts[0], ai_counts[1], ai.last_action]
	if _selected.is_empty():
		_sel_label.text = "Select units with left click or a drag box. Right-click a resource to gather, an own building to mutate a worker inside it, or the ground to move."
	else:
		var by_type := {}
		for id in _selected:
			var t := world.get_entity(id).type_id
			by_type[t] = by_type.get(t, 0) + 1
		var parts: PackedStringArray = []
		for t: String in by_type:
			parts.append("%d × %s" % [by_type[t], t])
		_sel_label.text = "Selected: %s" % ", ".join(parts)


func _counts(player: int) -> Array[int]:
	var w := 0
	var a := 0
	for e in world.entities():
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner == player:
			if world.data.units[e.type_id].has_tag(GameData.TAG_WORKER):
				w += 1
			else:
				a += 1
	return [w, a]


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
