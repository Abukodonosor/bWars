## Staging for the live unit portrait (unit_portrait.gd): the close camera on
## head and upper body, and three point lights tinted by the faction colour.
## Pure placement maths on a model's bounds, so it stays testable and the
## portrait script stays small.
extends RefCounted

const FOV := 28.0


## Units: aim at the front-upper part of the bounds (models face -Z, so the
## head is at the -Z end) from front-right and a little above. Buildings and
## resources: the whole bounds, three-quarter view.
static func frame(cam: Camera3D, box: AABB, close_up: bool) -> void:
	var c := box.get_center()
	var reach := maxf(0.4, box.size.length() * 0.5)
	var dir := Vector3(0.55, 0.5, -1.0).normalized()
	var aim := c
	if close_up:
		aim = c + Vector3(0, box.size.y * 0.22, -box.size.z * 0.28)
		reach = maxf(0.3, maxf(box.size.y, box.size.x) * 0.75)
		dir = Vector3(0.45, 0.25, -1.0).normalized()
	cam.fov = FOV
	var dist := reach / tan(deg_to_rad(FOV * 0.5)) * 1.02
	cam.look_at_from_position(aim + dir * dist, aim, Vector3.UP)


## Key (warm white nudged to the faction), fill (faction) and rim (behind,
## faction lightened), placed around `box` and scaled to its size.
static func light(lights: Array[OmniLight3D], box: AABB, tint: Color) -> void:
	var c := box.get_center()
	var r := maxf(0.5, box.size.length())
	var spots := [Vector3(1.2, 1.4, -1.6), Vector3(-1.6, 0.4, -0.8), Vector3(-0.3, 1.2, 1.8)]
	var colors := [Color("fff1d6").lerp(tint, 0.2), tint.lerp(Color.WHITE, 0.15), tint.lightened(0.45)]
	var energy := [1.6, 0.7, 1.4]
	for i in lights.size():
		var l := lights[i]
		l.position = c + spots[i] * r
		l.omni_range = r * 4.0
		l.light_color = colors[i]
		l.light_energy = energy[i]
		l.shadow_enabled = false


static func make_lights(parent: Node) -> Array[OmniLight3D]:
	var out: Array[OmniLight3D] = []
	for n in ["Key", "Fill", "Rim"]:
		var l := OmniLight3D.new()
		l.name = n
		parent.add_child(l)
		out.append(l)
	return out


static func make_env(parent: Node) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("6b5536")
	env.environment.ambient_light_energy = 0.45
	parent.add_child(env)
