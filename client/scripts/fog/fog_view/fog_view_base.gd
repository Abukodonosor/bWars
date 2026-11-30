## State, visibility queries, ghost buildings and the vision ring for
## fog_view.gd.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const Command = preload("res://sim/command.gd")
const Vision = preload("res://sim/vision.gd")
const FogMask = preload("res://scripts/fog/fog_mask.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const SHADER = preload("res://scripts/fog/fog_overlay.gdshader")

## Seconds between mask rebuilds, and the blend time to the new mask.
const REFRESH_SECONDS := 0.1
const BLEND_SECONDS := 0.25
## "Enemy spotted": at most one notice per this many seconds, pings per 1.5 s.
const NOTICE_GAP := 8.0
const PING_GAP := 1.5
## Dark and faint: a bright ring at the sight edge read as a harsh white rim.
const RING_COLOR := Color(0.03, 0.025, 0.015, 0.4)
const GHOST_COLOR := Color(0.55, 0.55, 0.6, 0.45)

## Asks the game to send a command (Callable(Command) -> void).
var issue: Callable
var world: World
var local_player := 0
## Whether this match allows the reveal toggle (vs bot, sandbox; never in an
## official versus match). Without it, the toggle only flips the vision ring.
var allow_reveal := false
var settings: RefCounted
var quality := "high"

var _reveal := false
var _overlay: MeshInstance3D
var _mat: ShaderMaterial
var _tex: ImageTexture
var _prev_tex: ImageTexture
var _tex_size := Vector2i.ZERO
var _version := -1
var _shown_reveal := false
var _refresh_left := 0.0
var _blend := 1.0
var _states := PackedByteArray()
var _minimap_tex: ImageTexture
var _ghosts: Dictionary = {}
var _ring: MeshInstance3D
var _ring_radius := 0.0
var _ring_id := -1
var _clock := 0.0
var _last_notice := -100.0
var _last_ping := -100.0


# --- What the player may see ---

## Explored-cell tint (map themes: cool haze in caves, warm in nests).
func set_tint(explored: Color) -> void:
	if _mat != null:
		_mat.set_shader_parameter("explored_color", Vector3(explored.r, explored.g, explored.b))


## Whether the shroud is active at all (match setting not Off).
func active() -> bool:
	return world != null and world.fog_enabled


## Map revealed right now (the local toggle, ahead of the sim by a tick).
func revealed() -> bool:
	return _reveal


## Whether `e` should be drawn and pickable for the local player.
func shows(e: Entity) -> bool:
	if world == null or not world.fog_enabled:
		return true
	if e.kind == Entity.Kind.RESOURCE:
		# Resource fields are terrain: shown once explored.
		return _reveal or world.vision.visibility(local_player, cell_of(e.position)) != Vision.UNEXPLORED
	if _reveal and not Vision.stealthed(e):
		return true
	return world.can_see(local_player, e)


func cell_of(p: Vector2i) -> Vector2i:
	var v := world.vision
	return Vector2i(floori(float(p.x - v.origin.x) / v.cell), floori(float(p.y - v.origin.y) / v.cell))


## World rect (x, z) the vision grid covers.
func grid_rect() -> Rect2:
	var v := world.vision
	return Rect2(Fixed.to_float(v.origin.x), Fixed.to_float(v.origin.y),
		Fixed.to_float(v.cell * v.w), Fixed.to_float(v.cell * v.h))


## Visibility states for the local player (FogMask states, one per cell).
func states() -> PackedByteArray:
	return _states


## Minimap overlay texture (null when fog is off or revealed).
func minimap_texture() -> Texture2D:
	return _minimap_tex if active() and not _reveal else null


func ghosts() -> Dictionary:
	return world.vision.ghosts(local_player) if active() else {}



# --- Ghost buildings ---

func _sync_ghosts() -> void:
	var g := ghosts()
	for id: int in _ghosts.keys():
		if not g.has(id) or _reveal:
			(_ghosts[id] as Node3D).queue_free()
			_ghosts.erase(id)
	if _reveal:
		return
	for id: int in g:
		if _ghosts.has(id):
			continue
		_ghosts[id] = _make_ghost(g[id])


func _make_ghost(info: Dictionary) -> Node3D:
	var bd = world.data.buildings.get(info["type_id"])
	var size := Vector2(4, 4)
	if bd != null:
		size = Vector2(Fixed.to_float(bd.half_extents.x) * 2.0, Fixed.to_float(bd.half_extents.y) * 2.0)
	var box := BoxMesh.new()
	box.size = Vector3(size.x * 0.9, 1.6, size.y * 0.9)
	var mi := MeshInstance3D.new()
	mi.name = "Ghost"
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tint: Color = EntityViews.player_color(int(info["owner"])).lerp(GHOST_COLOR, 0.6)
	tint.a = GHOST_COLOR.a
	m.albedo_color = tint
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = EntityViews.to_3d(info["position"]) + Vector3(0, 0.8, 0)
	mi.set_meta("ghost_of", info["type_id"])
	add_child(mi)
	return mi


# --- Vision ring ---

func _build_ring() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "VisionRing"
	var t := TorusMesh.new()
	t.inner_radius = 0.985
	t.outer_radius = 1.0
	t.rings = 64
	t.ring_segments = 4
	_ring.mesh = t
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = RING_COLOR
	_ring.material_override = m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


## Sight radius (world units) the ring should show for `e`: day and night
## sight when the clock exists (vision.sight goes through vision_range).
func ring_radius_for(e: Entity) -> float:
	return Fixed.to_float(world.vision.sight(e))


## Called each frame with the primary selected id and its interpolated position.
func update_ring(id: int, pos: Variant, delta: float) -> void:
	var e := world.get_entity(id) if id >= 0 else null
	var want: bool = settings != null and settings.vision_ring and active() and e != null and pos != null \
		and e.owner == local_player and not e.hidden
	_ring.visible = want
	if not want:
		_ring_id = -1
		return
	var target := ring_radius_for(e)
	if id != _ring_id:
		_ring_id = id
		_ring_radius = target
	# Day/night changes resize the ring smoothly rather than snapping.
	_ring_radius = lerpf(_ring_radius, target, clampf(delta * 3.0, 0.0, 1.0))
	_ring.position = (pos as Vector3) + Vector3(0, 0.08, 0)
	_ring.scale = Vector3(_ring_radius, 1.0, _ring_radius)


func ring_radius() -> float:
	return _ring_radius if _ring.visible else 0.0
