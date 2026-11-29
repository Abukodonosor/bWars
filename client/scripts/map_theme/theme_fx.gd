## Theme point lights and falling particles (theme_apply.gd). No light here
## casts shadows; the light count is capped per quality tier.
extends RefCounted

const LIGHT_HEIGHT := 5.0
const MAX_LIGHTS := 24
## A mineral patch further than this from every start gets a crystal light.
const SIDE_CAVE_DIST := 24.0


static func add_lights(game: Node, map, th: Dictionary, low: bool) -> void:
	var colors: Array = th["lights"]
	var spots: Array = []  # [Vector2, colour index]
	var starts: Array[Vector2] = []
	for s: Dictionary in map.start_locations:
		starts.append(Vector2(s["x"], s["y"]))
		spots.append([starts[-1], 0])
	spots.append([map.world_size() / 2.0, 1])
	if not low:
		for r: Dictionary in map.resources:
			var p := Vector2(r["x"], r["y"])
			if r["resource"] == "minerals" and starts.all(func(s: Vector2) -> bool: return s.distance_to(p) > SIDE_CAVE_DIST):
				spots.append([p, 2])
	var cap: int = starts.size() + 1 if low else MAX_LIGHTS
	var root := Node3D.new()
	root.name = "ThemeLights"
	game.add_child(root)
	for i in mini(spots.size(), cap):
		var p: Vector2 = spots[i][0]
		var l := OmniLight3D.new()
		l.light_color = colors[mini(spots[i][1], colors.size() - 1)]
		l.light_energy = th["light_energy"] * (0.7 if spots[i][1] == 2 else 1.0)
		l.omni_range = th["light_range"]
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		l.light_specular = 0.3
		l.position = Vector3(p.x, map.height_at(p) + LIGHT_HEIGHT, p.y)
		root.add_child(l)


## Particle kinds: amount, lifetime, box height, emitter height, direction,
## speed max, gravity, quad size, emissive, billboard mode.
const KINDS := {
	"drip": [70, 2.2, 1.0, 12.0, Vector3.DOWN, 2.0, -9.0, Vector2(0.05, 0.35), false, true],
	"dust": [70, 2.2, 1.0, 12.0, Vector3.DOWN, 2.0, -2.5, Vector2(0.09, 0.09), false, false],
	"spores": [90, 4.0, 1.0, 1.0, Vector3.UP, 0.8, 0.25, Vector2(0.09, 0.09), true, false],
	"fireflies": [60, 5.0, 2.0, 1.5, Vector3.UP, 0.4, 0.05, Vector2(0.12, 0.12), true, false],
	"sparkle": [80, 1.6, 4.0, 3.0, Vector3.UP, 0.3, 0.0, Vector2(0.07, 0.07), true, false],
}


## Drips, dust, spores, fireflies or sparkle in a box that follows the camera rig.
static func add_particles(rig: Node3D, th: Dictionary) -> void:
	var kind := str(th["particles"])
	if not KINDS.has(kind):
		return
	var k: Array = KINDS[kind]
	var p := CPUParticles3D.new()
	p.name = "ThemeParticles"
	p.local_coords = false
	p.amount = k[0]
	p.lifetime = k[1]
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(36, k[2], 26)
	p.position = Vector3(0, k[3], 0)
	p.direction = k[4]
	p.spread = 25.0 if kind != "fireflies" else 180.0
	p.initial_velocity_min = 0.2 if kind != "sparkle" else 0.0
	p.initial_velocity_max = k[5]
	p.gravity = Vector3(0, k[6], 0)
	if kind == "sparkle" or kind == "fireflies":
		# Twinkle: fade in and out over the particle's life.
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0))
		g.add_point(0.5, Color(1, 1, 1, 1))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
		p.color_ramp = g
	var q := QuadMesh.new()
	q.size = k[7]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = p.color_ramp != null
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if k[9] else BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = th["particle_color"]
	m.emission_enabled = k[8]
	m.emission = (th["particle_color"] as Color)
	q.material = m
	p.mesh = q
	rig.add_child(p)
