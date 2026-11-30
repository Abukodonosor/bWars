## The map's look for a match (game_start.gd _setup_map_match): terrain
## mesh and height hook, then props, big-prop name plates and ground
## guides. Two calls so the loader (loading_screen.gd) can show each step
## and draw a frame between them.
extends RefCounted

const EntityViews = preload("res://scripts/entity_views.gd")
const MapData = preload("res://sim/map_data.gd")
const TerrainRenderer = preload("res://editor/map/terrain_renderer.gd")
const ObjectVisuals = preload("res://editor/map/object_visuals.gd")
const PropField = preload("res://scripts/props/prop_field.gd")
const PropHover = preload("res://scripts/props/prop_hover.gd")
const TerrainFrames = preload("res://scripts/terrain_frames/terrain_frames.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")


## Terrain replaces the flat demo ground; heights flow through one hook.
static func build_terrain(g: Node3D, map: MapData) -> void:
	g.get_node("Ground").visible = false
	var terrain := TerrainRenderer.new()
	g.terrain = terrain
	g.add_child(terrain)
	terrain.set_map(map)
	EntityViews.height_at = func(x: float, z: float) -> float: return map.height_at(Vector2(x, z))
	g.camera_rig.height_at = EntityViews.height_at
	g.camera_rig.terrain_ray = func(o: Vector3, d: Vector3) -> Variant: return terrain.raycast(o, d)


## Ambient props as MultiMeshes (client/scripts/props); other kinds one node
## each; name plates over the big props; soft ground guides (visual only).
static func build_props(g: Node3D, map: MapData) -> void:
	var h := func(p: Vector2) -> float: return map.height_at(p)
	var props := PropField.new()
	g.add_child(props)
	for d in props.build(map.doodads, h, RenderSettings.current_level):
		var v: Node3D = ObjectVisuals.make_doodad(str(d["doodad"]), float(d.get("scale", 1.0)))
		v.position = Vector3(d["x"], map.height_at(Vector2(d["x"], d["y"])), d["y"])
		v.rotation.y = -deg_to_rad(float(d.get("facing", 0.0)))
		g.add_child(v)
	var prop_hover := PropHover.new()
	prop_hover.terrain_ray = g.camera_rig.terrain_ray
	prop_hover.busy = func(p: Vector2) -> bool: return (g.hud != null and g.hud.is_over_hud(p)) \
		or (g.hover != null and g.hover.hovered_id >= 0)
	g.add_child(prop_hover)
	prop_hover.set_props(map.doodads)
	var frames := TerrainFrames.new()
	g.add_child(frames)
	frames.build(map.frames, h, RenderSettings.current_level)
