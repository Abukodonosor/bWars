## Render game models to transparent PNGs for the website.
##
## Each model is built by the same registry the game uses, inside a SubViewport
## with a transparent background and the model gallery's key/fill/rim lights
## and environment (client/scenes/model_gallery.tscn), so a render looks like
## the unit on the battlefield, without the ground.
##
## Needs a real renderer: run it through tools/render_models.sh, which wraps it
## in xvfb-run so no window ever shows. Under --headless it only builds every
## model (a smoke check) and writes nothing.
##
##   godot --path client -s <abs>/tools/render_models.gd -- \
##       --list <file> --out <dir> [--size 768] [--frames 30]
## List file: one "race id [species]" per line; output <out>/<race>/<id>.png.
extends SceneTree

const Registry := preload("res://scripts/models/model_registry.gd")
const GALLERY := "res://scenes/model_gallery.tscn"
const TEAM := Color("d8432b")
const FLIGHT_HEIGHT := 2.5

var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _args := {}


func _initialize() -> void:
	_args = _parse(OS.get_cmdline_user_args())
	if not _args.has("list") or not _args.has("out"):
		push_error("usage: -- --list <file> --out <dir> [--size N] [--frames N]")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var jobs := _read_list(str(_args.list))
	var headless := DisplayServer.get_name() == "headless"
	_build_stage(int(_args.get("size", "768")))
	var ok := 0
	var failed: PackedStringArray = []
	for job in jobs:
		var model := _show(job.id, job.species)
		if model == null:
			failed.append(job.id)
			continue
		if headless:
			ok += 1
			continue
		for _i in int(_args.get("frames", "30")):
			await process_frame
		var img := _vp.get_texture().get_image()
		var path := str(_args.out).path_join(job.race).path_join(job.id + ".png")
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if img != null and img.save_png(path) == OK:
			ok += 1
		else:
			failed.append(job.id)
	print("[render_models] %d ok, %d failed%s %s" % [ok, failed.size(),
			" (headless: built only, nothing saved)" if headless else "", ", ".join(failed)])
	quit(0 if failed.is_empty() else 1)


func _read_list(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("cannot read %s" % path)
		return out
	while not f.eof_reached():
		var parts := f.get_line().strip_edges().split(" ", false)
		if parts.size() >= 2:
			out.append({"race": parts[0], "id": parts[1], "species": parts[2] if parts.size() > 2 else ""})
	return out


## SubViewport with the gallery's environment and lights, transparent sky.
func _build_stage(size: int) -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(size, size)
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	root.add_child(_vp)
	var gallery: Node = (load(GALLERY) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	for name in ["WorldEnvironment", "KeyLight", "FillLight", "RimLight"]:
		var n := gallery.get_node(name)
		gallery.remove_child(n)
		n.owner = null
		_vp.add_child(n)
	gallery.free()
	var env: Environment = (_vp.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = false
	env.ssao_enabled = false  # SSAO darkens the transparent edge into a halo
	(_vp.get_node("WorldEnvironment") as WorldEnvironment).environment = env
	(_vp.get_node("KeyLight") as Node3D).look_at_from_position(Vector3(-13, 12, -4), Vector3.ZERO)
	(_vp.get_node("FillLight") as Node3D).look_at_from_position(Vector3(10, 5, -8), Vector3.ZERO)
	(_vp.get_node("RimLight") as Node3D).look_at_from_position(Vector3(5, 6, 14), Vector3.ZERO)
	(_vp.get_node("KeyLight") as DirectionalLight3D).shadow_enabled = false
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.current = true


func _show(id: String, species: String) -> Node3D:
	if _holder != null:
		_holder.free()
	_holder = Node3D.new()
	_vp.add_child(_holder)
	var model := Registry.build(id, TEAM, species)
	if model == null:
		return null
	_holder.add_child(model)
	if model.get("auto_speed") != null:
		model.set("auto_speed", false)
	var air := Registry.is_air(id)
	if air:
		model.position.y = FLIGHT_HEIGHT
	_holder.rotation.y = deg_to_rad(-35.0 if Registry.BUILDINGS.has(id) else -55.0)
	_frame(model)
	return model


## Fit the camera to the model's visual bounds so tiny workers and capital
## monsters both fill the picture.
func _frame(model: Node3D) -> void:
	var box := _bounds(model)
	var center := box.get_center()
	var radius := maxf(box.size.length() * 0.5, 0.3)
	var dist := radius / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
	var dir := Vector3(0.35, 0.55, -1.0).normalized()
	_cam.position = center + dir * dist
	_cam.look_at(center)
	_cam.near = maxf(dist - radius * 2.0, 0.05)
	_cam.far = dist + radius * 2.0


func _bounds(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for vi in node.find_children("*", "VisualInstance3D", true, false):
		var v := vi as VisualInstance3D
		if not v.is_visible_in_tree():
			continue
		var b := v.global_transform * v.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box if not first else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))


static func _parse(args: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < args.size():
		if args[i].begins_with("--") and i + 1 < args.size():
			out[args[i].substr(2)] = args[i + 1]
			i += 1
		i += 1
	return out
