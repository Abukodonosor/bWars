## Feedback for whatever is under the cursor, updated by game.gd each
## frame but recomputed only when the hovered thing, Shift or the selection
## changes (or every 0.2 s for live numbers), so it costs next to nothing:
##   * a highlight ring in the hover colour (friendly green, enemy red,
##     creeps by difficulty, resources by kind) and a name plate;
##   * the context cursor (hover_info.cursor_for, art from cursor_art.gd);
##   * the detail card after resting DWELL seconds on a thing (at once with
##     Shift);
##   * with Shift: the hovered friendly unit's order lines,
##     and range rings: attack reach and sight of enemies and own towers,
##     heal reach of own healers.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const HoverInfo = preload("hover_info.gd")
const CursorArt = preload("cursor_art.gd")
const EntityViews = preload("entity_views.gd")
const ResBillboards = preload("res_billboards.gd")

const REFRESH := 0.2
## Seconds the cursor rests on a thing before its tooltip card shows.
const DWELL := 0.45

var world: World
var views: Node3D
var local_player := 0
## Map creep camps: entity id -> camp level (set by game.gd from the map).
var creep_levels := {}

## What the game shows now (tests read these).
var hovered_id := -1
var kind: int = HoverInfo.Kind.NONE
var color := Color.WHITE
var cursor: int = HoverInfo.Cursor.ARROW
var shift := false
var details := PackedStringArray()

var _reach: MeshInstance3D
var _sight: MeshInstance3D
var _heal: MeshInstance3D
## Resource glyphs over hovered / selected nodes and busy drop-offs.
var _glyphs: Node3D
var _age := 0.0
var _dwell := 0.0
var _applied_cursor := -1
var _headless := DisplayServer.get_name() == "headless"


func _ready() -> void:
	_reach = _make_ring(Color(1, 0.3, 0.25, 0.9))
	_sight = _make_ring(Color(1, 1, 1, 0.35))
	_heal = _make_ring(Color(0.4, 1, 0.5, 0.9))
	_glyphs = ResBillboards.new()
	add_child(_glyphs)


## e: entity under the cursor (or null); context for the cursor table.
func update(e: Entity, shift_held: bool, units: bool, workers: bool, can_attack: bool, targeting: String,
		ability: bool, placing: bool, delta: float) -> void:
	_age += delta
	var id := e.id if e != null else -1
	_dwell = _dwell + delta if id == hovered_id else 0.0
	var changed := id != hovered_id or shift_held != shift or _age >= REFRESH
	hovered_id = id
	shift = shift_held
	if changed:
		_age = 0.0
		kind = HoverInfo.classify(e, local_player, world)
		color = HoverInfo.color_for(kind, e, creep_levels.get(id, 0))
		details = HoverInfo.detail_lines(world, e, local_player, creep_levels.get(id, 0)) if (shift or _dwell >= DWELL) and e != null \
			else PackedStringArray()
	var own_site := e != null and kind == HoverInfo.Kind.FRIENDLY and e.kind == Entity.Kind.BUILDING and e.constructing
	cursor = HoverInfo.cursor_for(kind, units, workers, can_attack, own_site, targeting, ability, placing)
	_apply_cursor()
	views.hovered = id
	views.hover_color = color
	_place_rings(e)
	if not _headless:
		_glyphs.update(world, views, local_player, id, delta)


func _place_rings(e: Entity) -> void:
	var shown := shift and e != null and kind != HoverInfo.Kind.RESOURCE
	var r := HoverInfo.ranges(world, e) if shown else Vector2.ZERO
	var heal := HoverInfo.heal_range(world, e) if shown and kind == HoverInfo.Kind.FRIENDLY else 0.0
	# Own units' reach is on their selection lines already; Shift shows
	# enemies' and creeps' reach and sight, and own towers.
	var is_tower := e != null and e.kind == Entity.Kind.BUILDING and r.x > 0.0
	var reach := r.x if shown and (kind != HoverInfo.Kind.FRIENDLY or is_tower) else 0.0
	var sight := r.y if shown and kind != HoverInfo.Kind.FRIENDLY else 0.0
	var at := Vector3.ZERO
	if shown:
		var p: Variant = views.interpolated_position(e.id)
		at = p if p != null else EntityViews.to_3d(e.position)
	_set_ring(_reach, at, reach)
	_set_ring(_sight, at, sight)
	_set_ring(_heal, at, heal)


func ring_radius(which: String) -> float:
	var m: MeshInstance3D = {"reach": _reach, "sight": _sight, "heal": _heal}[which]
	return m.scale.x if m.visible else 0.0


func _apply_cursor() -> void:
	if cursor == _applied_cursor:
		return
	_applied_cursor = cursor
	if _headless:
		return
	var a: Array = CursorArt.art(cursor)
	Input.set_custom_mouse_cursor(a[0], Input.CURSOR_ARROW, a[1])


func reset_cursor() -> void:
	_applied_cursor = -1
	if not _headless:
		Input.set_custom_mouse_cursor(null)


func _set_ring(m: MeshInstance3D, at: Vector3, radius: float) -> void:
	m.visible = radius > 0.0
	if m.visible:
		m.position = Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.06, at.z)
		m.scale = Vector3(radius, 1.0, radius)


func _make_ring(c: Color) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.985
	torus.outer_radius = 1.0
	torus.rings = 64
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	var m := MeshInstance3D.new()
	m.mesh = torus
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m
