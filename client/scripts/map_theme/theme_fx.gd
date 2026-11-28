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


## Drips, dust or spores in a box that follows the camera rig.
static func add_particles(rig: Node3D, th: Dictionary) -> void:
	var kind := str(th["particles"])
	if kind.is_empty():
		return
	var p := CPUParticles3D.new()
	p.name = "ThemeParticles"
	p.local_coords = false
	p.amount = 90 if kind == "spores" else 70
	p.lifetime = 4.0 if kind == "spores" else 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(36, 1, 26)
	p.position = Vector3(0, 12 if kind != "spores" else 1, 0)
	p.direction = Vector3.UP if kind == "spores" else Vector3.DOWN
	p.spread = 25.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.8 if kind == "spores" else 2.0
	p.gravity = Vector3(0, 0.25, 0) if kind == "spores" else Vector3(0, -9.0 if kind == "drip" else -2.5, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.35) if kind == "drip" else Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if kind == "drip" else BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = th["particle_color"]
	m.emission_enabled = kind == "spores"
	m.emission = (th["particle_color"] as Color)
	q.material = m
	p.mesh = q
	rig.add_child(p)
