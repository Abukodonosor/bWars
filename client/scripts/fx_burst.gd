## One-shot particle burst (hit sparks, ichor droplets, dirt chunks) drawn
## as a single MultiMesh and simulated in a few lines: deterministic, no
## particle shaders to compile mid-fight, and cheap on the low preset.
## Frees itself when the last particle dies. Optionally leaves a ground splat.
extends "res://scripts/fx_burst/burst_base.gd"


## Bright, fast, short-lived chitin sparks thrown back toward the attacker.
static func sparks(at: Vector3, toward: Vector3, strength := 1.0) -> Node3D:
	var b := new()
	var n := RenderSettings.particles(int(8 * strength) + 4)
	b._setup(at, n, _material("spark", Color(1.0, 0.85, 0.5), 6.0), _shape("shard"), 0.28, 4.0, 0.5)
	b._stretch = 0.06
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		var d := (toward + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.2), rng.randf_range(-1, 1))).normalized()
		b._vel[i] = d * rng.randf_range(3.0, 6.5) * strength
		b._size[i] = rng.randf_range(0.02, 0.04)
		b._life[i] = rng.randf_range(0.12, 0.28)
	return b


## Haemolymph droplets: a slower, wet puff that arcs and falls, leaving a
## splat on the ground.
static func ichor(at: Vector3, color: Color, strength := 1.0) -> Node3D:
	var b := new()
	var n := RenderSettings.particles(int(10 * strength) + 4)
	b._setup(at, n, _material("ichor_%s" % color.to_html(), color, 0.25), _shape("sphere"), 0.8, 9.0, 1.2)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1.4), rng.randf_range(-1, 1)).normalized()
		b._vel[i] = d * rng.randf_range(1.2, 3.2) * sqrt(strength)
		b._size[i] = rng.randf_range(0.035, 0.07) * (0.8 + 0.2 * strength)
		b._life[i] = rng.randf_range(0.4, 0.8)
	b._add_splat(at, color, 0.35 + 0.25 * strength)
	return b


## Clods of earth knocked off a building.
static func dirt(at: Vector3, strength := 1.0) -> Node3D:
	var b := new()
	var n := RenderSettings.particles(int(8 * strength) + 4)
	b._setup(at, n, _material("dirt", Color(0.33, 0.24, 0.16), 0.0), _shape("shard"), 0.7, 9.0, 0.8)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.4, 1.3), rng.randf_range(-1, 1)).normalized()
		b._vel[i] = d * rng.randf_range(1.5, 3.5)
		b._size[i] = rng.randf_range(0.05, 0.11)
		b._life[i] = rng.randf_range(0.4, 0.7)
	return b


## Acid/venom impact: droplets plus a sizzling splat.
static func splash(at: Vector3, color: Color, strength := 1.0) -> Node3D:
	var b := new()
	var n := RenderSettings.particles(int(12 * strength) + 6)
	b._setup(at, n, _material("splash_%s" % color.to_html(), color, 1.6), _shape("sphere"), 0.6, 8.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.5, 1.6), rng.randf_range(-1, 1)).normalized()
		b._vel[i] = d * rng.randf_range(1.5, 3.8)
		b._size[i] = rng.randf_range(0.03, 0.06)
		b._life[i] = rng.randf_range(0.25, 0.55)
	b._add_splat(at, color, 0.5 * strength)
	return b


## A slow, rising puff of smoke over a damaged building.
static func smoke(at: Vector3, strength := 1.0) -> Node3D:
	var b := new()
	var n := RenderSettings.particles(3)
	var m := _material("smoke", Color(0.22, 0.2, 0.19, 0.5), 0.0)
	b._setup(at, n, m, _shape("sphere"), 2.2, -0.6, 0.6)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		b._vel[i] = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.5, 0.9), rng.randf_range(-0.2, 0.2))
		b._size[i] = rng.randf_range(0.18, 0.3) * (0.7 + 0.5 * strength)
		b._life[i] = rng.randf_range(1.4, 2.2)
	b._grow = 0.35
	return b


## Small particles of a worker's job: "chips" (crystal shards), "juice"
## (food drops), "dust" (packed soil), "silk" (spider threads), "resin".
## Null for unknown kinds. Scaled by the quality preset's particle budget.
static func work(kind: String, at: Vector3) -> Node3D:
	var spec := {
		"chips": [Color(0.4, 0.8, 1.0), 1.2, "shard", 5, 2.2, 0.025],
		"juice": [Color(0.75, 0.2, 0.25), 0.2, "sphere", 4, 1.4, 0.022],
		"dust": [Color(0.45, 0.35, 0.25), 0.0, "sphere", 6, 1.0, 0.04],
		"silk": [Color(0.92, 0.92, 0.95), 0.4, "shard", 4, 0.8, 0.015],
		"resin": [Color(1.0, 0.65, 0.2), 0.8, "sphere", 3, 1.2, 0.03],
	}
	if not spec.has(kind):
		return null
	var k: Array = spec[kind]
	var b := new()
	var n := RenderSettings.particles(int(k[3]))
	b._setup(at, n, _material("work_" + kind, k[0], k[1]), _shape(k[2]), 0.5, 6.0 if kind != "silk" else 1.5, 1.5)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.4, 1.3), rng.randf_range(-1, 1)).normalized()
		b._vel[i] = d * rng.randf_range(0.6, 1.0) * float(k[4])
		b._size[i] = float(k[5]) * rng.randf_range(0.7, 1.3)
		b._life[i] = rng.randf_range(0.25, 0.5)
	return b


## Expanding shockwave ring on the ground (catapult impacts).
static func shockwave(at: Vector3, radius: float, color: Color) -> Node3D:
	var ring := MeshInstance3D.new()
	ring.name = "Shockwave"
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 40
	ring.mesh = t
	ring.material_override = _material("shock_%s" % color.to_html(), Color(color.lightened(0.4), 0.7), 3.0)
	(ring.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	(ring.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	ring.ready.connect(func() -> void:
		ring.global_position = at + Vector3(0, 0.08, 0)
		ring.scale = Vector3(0.2, 1.0, 0.2)
		var tw := ring.create_tween().set_parallel(true)
		var r := radius * 1.35
		tw.tween_property(ring, "scale", Vector3(r, 1.0, r), 0.35).set_ease(Tween.EASE_OUT)
		tw.tween_property(ring, "transparency", 1.0, 0.35)
		tw.chain().tween_callback(ring.queue_free))
	return ring


## Scorch / acid burn left on the ground by a siege shell; fades slowly.
static func scorch(at: Vector3, radius: float, style: String) -> Node3D:
	var b := new()
	b._setup(at, 0, _material("scorch", Color.BLACK, 0.0), _shape("sphere"), 0.0, 0.0, 0.0)
	var c := Color(0.08, 0.1, 0.03) if style == "acid_shell" else (Color(0.75, 0.78, 0.8) if style == "silk_ball" else Color(0.1, 0.08, 0.06))
	b._add_splat(at, c, radius * 0.9)
	b._t = -4.0   # keep the (empty) burst alive while the scorch fades
	return b


## White impact star: a bright cross flash that pops and fades in 0.15 s,
## readable at RTS distance. Always faces the camera.
static func star(at: Vector3, size := 0.5) -> Node3D:
	var b := new()
	b._setup(at, 2, _material("star", Color(1, 1, 0.92), 8.0), _shape("shard"), 0.15, 0.0, 0.0)
	b._star = size
	for i in 2:
		b._life[i] = 0.15
		b._size[i] = size
	return b


## Swing trail: a fading ribbon of stretched shards along `points` (world).
static func trail(points: PackedVector3Array, color: Color) -> Node3D:
	if points.size() < 2 or RenderSettings.particles(10) < 5:
		return null   # skipped on the low preset
	var b := new()
	var n := points.size() - 1
	b._setup(points[0], n, _material("trail_%s" % color.to_html(), color, 2.5), _shape("shard"), 0.2, 0.0, 0.0)
	b._trail = points
	for i in n:
		b._life[i] = 0.12 + 0.1 * float(i) / n
		b._size[i] = 0.025
	return b
