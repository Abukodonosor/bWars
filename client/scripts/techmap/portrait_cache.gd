## Small 3D portraits of the real models for the tech map: each id is built
## through ModelFactory in its own SubViewport (own world, transparent
## background, fixed three-quarter camera and light), rendered once, copied
## to an ImageTexture and cached for the process. Lazy and one at a time so
## opening the map never stalls a frame for long. Headless (no renderer)
## and failed renders fall back to the icon library.
##
##   cache.request("ant_soldier", "unit", 0.5, "red_ants", func(t: Texture2D) -> void: rect.texture = t)
extends Node

const ModelFactory = preload("res://scripts/model_factory.gd")
const IconLibrary = preload("res://scripts/ui/icon_library.gd")

const SIZE := 128
const TEAM := Color("c8a050")
## Camera direction: in front (models face -Z), right and above.
const VIEW_DIR := Vector3(0.55, 0.55, -1.0)
const FOV := 30.0

## "id|species" -> Texture2D, shared by every map instance.
static var _done: Dictionary = {}
var _queue: Array[Dictionary] = []
var _busy := false


## The best picture available now (portrait, else icon); `on_ready` gets the
## portrait later when it still has to be rendered.
func request(id: String, kind: String, radius: float, species: String, on_ready: Callable) -> Texture2D:
	var key := id + "|" + species
	if _done.has(key):
		return _done[key]
	if not _can_render():
		return fallback(id, kind)
	for q in _queue:
		if q["key"] == key:
			(q["cbs"] as Array).append(on_ready)
			return fallback(id, kind)
	_queue.append({"key": key, "id": id, "kind": kind, "radius": radius, "species": species, "cbs": [on_ready]})
	_pump.call_deferred()
	return fallback(id, kind)


static func fallback(id: String, kind: String) -> Texture2D:
	var k := "units" if kind in ["unit", "worker"] else ("heroes" if kind == "hero" else "buildings")
	if kind == "step" or kind == "upgrade":
		k = "mutations"
	return IconLibrary.icon(id, k)


func _can_render() -> bool:
	return DisplayServer.get_name() != "headless" and is_inside_tree()


func _pump() -> void:
	if _busy or _queue.is_empty() or not is_inside_tree():
		return
	_busy = true
	var q: Dictionary = _queue.pop_front()
	var tex := await _render(q)
	if tex != null:
		_done[q["key"]] = tex
		for cb: Callable in q["cbs"]:
			if cb.is_valid():
				cb.call(tex)
	_busy = false
	_pump.call_deferred()


func _render(q: Dictionary) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var cat := ModelFactory.Category.BUILDING if q["kind"] in ["building", "step", "upgrade"] \
		else ModelFactory.Category.UNIT
	var model := ModelFactory.create(q["id"], cat, TEAM, maxf(0.3, q["radius"]), q["kind"] == "worker", 0.0,
		q["species"])
	if model == null:
		vp.queue_free()
		return null
	vp.add_child(model)
	_stage(vp, ModelFactory.model_aabb(model))
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image() if is_instance_valid(vp) else null
	if is_instance_valid(vp):
		vp.queue_free()
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


## Fixed camera framing the model's bounds, a key light and soft ambient.
static func _stage(vp: SubViewport, box: AABB) -> void:
	var centre := box.get_center()
	var reach := maxf(0.5, box.size.length() * 0.5)
	var cam := Camera3D.new()
	cam.fov = FOV
	var dist := reach / tan(deg_to_rad(FOV * 0.5)) * 1.05
	cam.position = centre + VIEW_DIR.normalized() * dist
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, centre, Vector3.UP)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.72, 0.68)
	env.environment.ambient_light_energy = 0.7
	vp.add_child(env)
