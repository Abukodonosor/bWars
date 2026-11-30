## State and object visuals of map_view.gd (split out to keep files short).
## Chain: map_view_base.gd <- map_view_scene.gd <- map_view.gd; always
## instantiate map_view.gd.
extends Control

signal hover_changed(world: Vector2, valid: bool)
signal status(text: String)
## Emitted after the viewport finished a tool gesture that the panel cares about.
signal tool_finished(tool: String)

const CollisionDef = preload("res://sim/collision_def.gd")
const MapDocument = preload("map_document.gd")
const TerrainRenderer = preload("terrain_renderer.gd")
const Visuals = preload("object_visuals.gd")
const EditorCamera = preload("editor_camera.gd")
const ETheme = preload("res://editor/ui/editor_theme.gd")

enum Tool { SELECT, TERRAIN, PLACE }

## Brush dabs per second while the mouse is held.
const DAB_RATE := 24.0
const PICK_SLACK_PX := 12.0

var doc: MapDocument
## DataRepo, for unit/building radii and tags. May be null in tests.
var repo
var tool: Tool = Tool.SELECT
var brush: MapDocument.Brush = MapDocument.Brush.RAISE
var brush_radius := 6.0
var brush_strength := 0.5
var paint_index := 0
## What PLACE puts down: {"list": "units", "fields": {...}, "label": "Spider Widow"}.
var place_spec: Dictionary = {}
var show_grid := false:
	set(v):
		show_grid = v
		if terrain:
			terrain.show_grid = v
var show_pathing := false
var show_regions := false:
	set(v):
		if v != show_regions:
			show_regions = v
			if doc != null:
				_rebuild_objects()

var terrain: TerrainRenderer
var rig: EditorCamera
var _viewport: SubViewport
var _container: SubViewportContainer
var _objects_root: Node3D
var _links: MeshInstance3D
var _ghost: Node3D
var _box: Panel
var _hint: Label

var _hover_world := Vector2(-1, -1)
var _hover_valid := false
var _painting := false
var _dab_accum := 0.0
var _press_pos := Vector2.ZERO
var _press_world := Vector2.ZERO
var _box_selecting := false
var _dragging := false
var _drag_started := false
var _drag_offsets: Dictionary = {}
var _panning := false
var _pan_last := Vector2.ZERO
var _pending_tunnel := -1
## sel id -> Node3D
var _visuals: Dictionary = {}


# --- Object visuals ---

func _unit_info(unit_id: String) -> Dictionary:
	return repo.get_data("unit", unit_id) if repo != null else {}


func _building_info(building_id: String) -> Dictionary:
	return repo.get_data("building", building_id) if repo != null else {}


func _ground_y(o: Dictionary) -> float:
	return doc.map.height_at(Vector2(o["x"], o["y"]))


func _rebuild_objects() -> void:
	for c in _objects_root.get_children():
		c.queue_free()
	_visuals.clear()
	var m := doc.map
	for s in m.start_locations:
		_add_visual(-(int(s["player"]) + 1), s, Visuals.make_start(int(s["player"])), 3.0)
	for r in m.resources:
		_add_visual(r["id"], r, Visuals.make_resource(str(r["resource"]), int(r["amount"])), 1.2)
	for b in m.buildings:
		var info := _building_info(str(b["building"]))
		var radius := CollisionDef.footprint_radius(info)
		var v := Visuals.make_building(radius, ETheme.player_color(int(b.get("owner", -1))), info.get("tags", []))
		_add_visual(b["id"], b, v, radius)
	for u in m.units:
		var info := _unit_info(str(u["unit"]))
		var radius := CollisionDef.unit_radius(info)
		var v := Visuals.make_unit(radius * 1.6, ETheme.player_color(int(u.get("owner", -1))),
			info.get("movement", "ground") == "air", (info.get("tags", []) as Array).has("worker"))
		_add_visual(u["id"], u, v, radius * 1.6)
	for c in m.creep_camps:
		_add_visual(c["id"], c, Visuals.make_camp(float(c.get("guard_radius", 6.0)), int(c.get("level", 1))), 0.8)
	for s in m.expansion_sites:
		_add_visual(s["id"], s, Visuals.ring(float(s.get("radius", 6.0)), 0.35, Color("#ffd34a") if s.has("player") else Color("#f2e6b8")), 0.8)
	for d in m.doodads:
		_add_visual(d["id"], d, Visuals.make_doodad(str(d["doodad"]), float(d.get("scale", 1.0))), 0.8 * float(d.get("scale", 1.0)))
	for r in m.regions:
		# Regions only matter while working on them; elsewhere they are clutter.
		if show_regions or doc.selection.has(int(r["id"])):
			_add_visual(r["id"], r, Visuals.make_region(float(r["w"]), float(r["h"])), 0.0, false)
	_rebuild_links()


func _add_visual(sel_id: int, o: Dictionary, node: Node3D, radius: float, centered: bool = true) -> void:
	node.position = Vector3(o["x"], _ground_y(o) if centered else doc.map.height_at(Vector2(o["x"], o["y"])) - 0.5, o["y"])
	if o.has("facing"):
		node.rotation.y = -deg_to_rad(float(o["facing"]))
	if doc.selection.has(sel_id):
		if centered:
			node.add_child(Visuals.make_selection(radius))
		else:
			node.add_child(Visuals.make_selection(0.6))
	_objects_root.add_child(node)
	_visuals[sel_id] = node


## Arcs between linked tunnel entrances and from creeps to their camp.
func _rebuild_links() -> void:
	var im := ImmediateMesh.new()
	var any := false
	var m := doc.map
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for b in m.buildings:
		if b.has("linked_to") and int(b["id"]) < int(b["linked_to"]):
			var o := m.find_object(int(b["linked_to"]))
			if o.is_empty():
				continue
			any = true
			var a3 := Vector3(b["x"], _ground_y(b) + 0.5, b["y"])
			var b3 := Vector3(o["x"], _ground_y(o) + 0.5, o["y"])
			var lift := a3.distance_to(b3) * 0.18
			var prev := a3
			for i in range(1, 33):
				var t := i / 32.0
				var p := a3.lerp(b3, t) + Vector3(0, sin(t * PI) * lift, 0)
				im.surface_set_color(Color(0.95, 0.7, 0.35, 0.9))
				im.surface_add_vertex(prev)
				im.surface_set_color(Color(0.95, 0.7, 0.35, 0.9))
				im.surface_add_vertex(p)
				prev = p
	if not any:
		im.surface_set_color(Color.TRANSPARENT)
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	_links.mesh = im
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_links.material_override = lm
