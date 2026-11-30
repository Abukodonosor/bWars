## Name plate for the big props under the cursor ("Giant Toadstool", "Fallen
## Giant Log"): the props wall the map, so the player can tell what blocks a
## lane. Names come from prop_table.gd ("name"); a prop is hit inside its
## footprint circles or its cap / outline blob. Re-picked only when the
## cursor moves (and every 10 frames), against a coarse bucket grid, so it
## costs next to nothing. Hidden while `busy` returns true (an entity is
## hovered, or the cursor is over the HUD).
extends CanvasLayer

const PropTable = preload("prop_table.gd")

## World units per lookup bucket.
const BUCKET := 16.0

## (origin: Vector3, dir: Vector3) -> Variant (Vector3 hit on the ground, or null).
var terrain_ray: Callable
## (screen_pos: Vector2) -> bool: true hides the plate.
var busy: Callable

var _buckets := {}
var _label: Label
var _last := Vector2(-1, -1)


func _ready() -> void:
	layer = 4
	_label = Label.new()
	_label.visible = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color("#f2e6c8"))
	_label.add_theme_color_override("font_outline_color", Color("#1c1712"))
	_label.add_theme_constant_override("outline_size", 5)
	add_child(_label)


## Indexes the named blocking props of `doodads` (map objects, world units).
func set_props(doodads: Array) -> void:
	_buckets.clear()
	for d: Variant in doodads:
		if not d is Dictionary or not bool(d.get("blocking", false)):
			continue
		var e: Variant = PropTable.entry(str(d.get("doodad", "")))
		if not e is Dictionary or not e.has("name"):
			continue
		var s := float(d.get("scale", 1.0))
		var discs: Array = []
		var foot: Variant = d.get("footprint")
		if foot is Array and not (foot as Array).is_empty():
			for c: Variant in foot:
				discs.append(Vector3(float(c[0]), float(c[1]), float(c[2]) + 0.5))
		else:
			var r := maxf(float(d.get("radius", 0.8 * s)), float(e.get("blob", 0.0)) * s)
			discs.append(Vector3(float(d["x"]), float(d["y"]), r))
		var item := {"name": str(e["name"]), "discs": discs}
		for c: Vector3 in discs:
			var key := Vector2i(floori(c.x / BUCKET), floori(c.y / BUCKET))
			if not _buckets.has(key):
				_buckets[key] = []
			if not (_buckets[key] as Array).has(item):
				_buckets[key].append(item)


## Name of the prop at ground point `p` (world x, z), or "".
func name_at(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	var key := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for item: Dictionary in _buckets.get(key + Vector2i(dx, dy), []):
				for c: Vector3 in item["discs"]:
					var d := p.distance_to(Vector2(c.x, c.y)) / c.z
					if d <= 1.0 and d < best_d:
						best = item["name"]
						best_d = d
	return best


func _process(_delta: float) -> void:
	if _buckets.is_empty() or not terrain_ray.is_valid():
		return
	var pos := get_viewport().get_mouse_position()
	if pos == _last and Engine.get_process_frames() % 10 != 0:
		return
	_last = pos
	var cam := get_viewport().get_camera_3d()
	var text := ""
	if cam != null and not (busy.is_valid() and bool(busy.call(pos))):
		var hit: Variant = terrain_ray.call(cam.project_ray_origin(pos), cam.project_ray_normal(pos))
		if hit is Vector3:
			text = name_at(Vector2(hit.x, hit.z))
	_label.visible = text != ""
	if _label.visible:
		_label.text = text
		_label.position = pos + Vector2(18, -26)
