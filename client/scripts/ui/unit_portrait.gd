## Live 3D portrait of the selected (or active-subgroup) type, centre panel:
## the real ModelFactory model in its own 160x160 SubViewport, a close camera
## on head and upper body, three faction-tinted point lights (portrait_stage),
## the team colour ring behind and a dark chitin vignette with a gold frame.
## Units idle (their rig's idle plus breathing, a slow head turn and an
## antenna twitch) and render at 20 fps; buildings render once. Models are
## cached per type and owner (hidden, not freed) so Tab cycling is instant.
## Heroes get a heavier gold frame, a level badge and HP / mana bars.
extends Control

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const ModelFactory = preload("res://scripts/model_factory.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Stage = preload("portrait_stage.gd")
const Badge = preload("unit_class_badge.gd")
const ChurnOverlay = preload("ui_churn_overlay.gd")

const RENDER := 160
const FPS := 20.0
const CACHE_MAX := 10
const BAR_H := 22.0
const GOLD := Color("ffcf5a")
const BRONZE := Color("8a5c21")
const CHITIN := Color("120d08")

var world: World
var _vp: SubViewport
var _cam: Camera3D
var _lights: Array[OmniLight3D] = []
var _view: TextureRect
var _overlay: Control
## "type|owner" -> Node3D holder; _order is least recently used first.
var _cache := {}
var _order: Array[String] = []
var _key := ""
var _id := -1
var _hero := false
var _animated := false
var _class := ""
var _team := Color.WHITE
var _t := 0.0
var _frame_acc := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	_vp = SubViewport.new()
	_vp.size = Vector2i(RENDER, RENDER)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	Stage.make_env(_vp)
	_lights = Stage.make_lights(_vp)
	_cam = Camera3D.new()
	_cam.current = true
	_vp.add_child(_cam)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	resized.connect(_layout)
	# After the insect rig (priority 0) so the antenna twitch adds to its pose.
	process_priority = 100


## Shows `e`'s type; a no-op when that type and owner are already up.
func show_entity(e: Entity) -> void:
	if e == null or world == null:
		return
	_id = e.id
	_hero = e.kind == Entity.Kind.UNIT and world.heroes.record_of(e) != null
	_class = Badge.classify(world.data, e.type_id) if e.kind == Entity.Kind.UNIT else ""
	_team = EntityViews.player_color(e.owner)
	_layout()
	var key := "%s|%d" % [e.type_id, e.owner]
	if key == _key:
		return
	if _cache.has(_key):
		_park(_cache[_key], false)
	_key = key
	_animated = e.kind == Entity.Kind.UNIT
	var holder: Node3D = _cache.get(key)
	if holder == null:
		holder = _build(e)
		_cache[key] = holder
		_evict()
	_order.erase(key)
	_order.append(key)
	_park(holder, true)
	var box: AABB = holder.get_meta("box")
	Stage.frame(_cam, box, _animated)
	Stage.light(_lights, box, _faction_tint(e))
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	ChurnOverlay.notes["portrait"] = "%s  cached %d  %s" % [key, _cache.size(), "20fps" if _animated else "once"]
	queue_redraw()


func _build(e: Entity) -> Node3D:
	var cat := ModelFactory.Category.RESOURCE
	var worker := false
	if e.kind == Entity.Kind.UNIT:
		cat = ModelFactory.Category.UNIT
		worker = world.data.units[e.type_id].has_tag("worker")
	elif e.kind == Entity.Kind.BUILDING:
		cat = ModelFactory.Category.BUILDING
	var holder := Node3D.new()
	_vp.add_child(holder)
	var model := ModelFactory.create(e.type_id, cat, _team, Fixed.to_float(e.radius), worker)
	if model != null:
		holder.add_child(model)
		holder.set_meta("box", ModelFactory.model_aabb(model))
	else:
		holder.set_meta("box", AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE))
	return holder


## Hidden cached models also stop their rig's per-frame posing.
static func _park(holder: Node3D, on: bool) -> void:
	holder.visible = on
	holder.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _evict() -> void:
	while _order.size() >= CACHE_MAX:
		var old: String = _order.pop_front()
		if old != _key and _cache.has(old):
			(_cache[old] as Node3D).queue_free()
			_cache.erase(old)


## Faction colour when the data has one, else the player's team colour.
func _faction_tint(e: Entity) -> Color:
	var def = world.data.units.get(e.type_id) if e.kind == Entity.Kind.UNIT else world.data.buildings.get(e.type_id)
	var f = world.data.factions.get(def.faction) if def != null else null
	var c = f.get("color") if f != null else null
	return Color(c) if c is String and Color.html_is_valid(c) else _team


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not _cache.has(_key):
		return
	if _hero:
		_overlay.queue_redraw()
	if not _animated:
		return
	_t += delta
	_frame_acc += delta
	if _frame_acc < 1.0 / FPS:
		return
	_frame_acc = 0.0
	var holder: Node3D = _cache[_key]
	# Breathing and a slow look around; the rig's own idle runs underneath.
	holder.scale = Vector3(1.0, 1.0 + 0.018 * sin(_t * 2.4), 1.0)
	holder.rotation.y = 0.16 * sin(_t * 0.55)
	_twitch(holder)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## A short antenna flick every few seconds, on rigs that have antennae.
func _twitch(holder: Node3D) -> void:
	if holder.get_child_count() == 0:
		return
	var rig := holder.get_child(0)
	var sk = rig.get("skeleton")
	var ants = rig.get("antennae")
	if not (sk is Skeleton3D) or not (ants is Array):
		return
	var phase := fmod(_t, 3.7)
	if phase > 0.35:
		return
	var a := sin(phase / 0.35 * PI) * 0.25
	for i in (ants as Array).size():
		var b: int = ants[i]
		var q: Quaternion = sk.get_bone_pose_rotation(b)
		sk.set_bone_pose_rotation(b, q * Quaternion(Vector3.RIGHT, a * (1.0 if i % 2 == 0 else 0.7)))


func _layout() -> void:
	var bars := BAR_H if _hero else 0.0
	_view.position = Vector2(4, 4)
	_view.size = Vector2(maxf(size.x - 8, 1), maxf(size.y - 8 - bars, 1))
	_overlay.queue_redraw()
	queue_redraw()


## Background behind the model: chitin, then the team ring.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), CHITIN)
	var r := _view.get_rect()
	var c := r.get_center()
	var rad := minf(r.size.x, r.size.y) * 0.46
	draw_circle(c, rad, _team.darkened(0.72))
	draw_arc(c, rad, 0, TAU, 48, Color(_team, 0.8), 3.0, true)
	draw_arc(c, rad - 5, 0, TAU, 48, Color(_team.lightened(0.3), 0.25), 1.5, true)


## Vignette, frame, class badge; heroes: level badge and bars.
func _draw_overlay() -> void:
	var o := _overlay
	var r := _view.get_rect()
	for i in 10:
		o.draw_rect(r.grow(-i * 2.0), Color(0, 0, 0, 0.09 * (10 - i) / 10.0), false, 2.0)
	o.draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), GOLD if _hero else BRONZE, false, 4.0 if _hero else 2.0)
	Badge.draw(o, r, _class, 6.5, 4.0)
	if not _hero or world == null:
		return
	var e := world.get_entity(_id)
	var rec = world.heroes.record_of(e) if e != null else null
	if rec == null:
		return
	var font := get_theme_default_font()
	var lc := r.end - Vector2(14, 14)
	o.draw_circle(lc, 12.0, Color("2a1a08"))
	o.draw_arc(lc, 12.0, 0, TAU, 24, GOLD, 2.0, true)
	o.draw_string(font, lc + Vector2(-12, 5), str(rec.level), HORIZONTAL_ALIGNMENT_CENTER, 24, 14, Color("ffd34a"))
	var y := r.end.y + 4
	_bar(Rect2(6, y, size.x - 12, 7), float(e.hp) / maxi(world.max_hp(e), 1), Color("4fd64a"))
	var mm: int = world.abilities.max_mana(e)
	_bar(Rect2(6, y + 10, size.x - 12, 6), float(world.abilities.mana(e)) / maxi(mm, 1), Color("4a8cff"))


func _bar(r: Rect2, frac: float, col: Color) -> void:
	_overlay.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.85))
	_overlay.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)

