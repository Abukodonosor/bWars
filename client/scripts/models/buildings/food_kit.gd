## Shared parts of the six food drop-off buildings (aphid pasture, web
## larder, fungus garden, carrion pit, comb larder, blood pool): all low
## and wide, never towers. Their small animated details (herded aphids,
## swaying cocoons, wriggling larvae, flies, bubbles, drips) are prop
## motions that finish() drops on Low quality, so there the whole building
## merges into a few static meshes.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Food := preload("res://scripts/models/food_looks.gd")


static func low_quality() -> bool:
	var rs: GDScript = load("res://scripts/render_settings.gd")
	return str(rs.get("current_level")) == "low"


## Last call of every food building: cheap and static on Low.
static func finish(r: Node3D) -> Node3D:
	if low_quality():
		var motions: Array = r.get("motions")
		motions.clear()
	return r


## Low wide basin: a lathe rim `radius` across and `h` high around a dished floor.
static func basin(b: Node3D, key: String, radius: float, h: float, mat: Material, seed_value := 3) -> void:
	B.part(b, B.mesh("food_basin_" + key, func(): return Kit.lathe(PackedVector2Array([Vector2(radius, 0),
			Vector2(radius * 0.94, h * 0.8), Vector2(radius * 0.84, h), Vector2(radius * 0.74, h * 0.55),
			Vector2(radius * 0.5, h * 0.25), Vector2(0, h * 0.2)]), 28, 0.12, seed_value)), mat, Vector3.ZERO)


## Flat ellipsoid surface (bed, pool, comb floor) at height `y`.
static func surface(b: Node3D, key: String, radius: float, y: float, mat: Material) -> MeshInstance3D:
	return B.part(b, B.mesh("food_surface_" + key, func(): return Kit.ellipsoid(Vector3(radius, 0.04, radius), Callable(),
			1.0, 6, 24)), mat, Vector3(0, y, 0))


## A glossy drop that bobs (honeydew, nectar): `mat` glows.
static func drip(r: Node3D, parent: Node3D, at: Vector3, mat: Material, phase: float) -> void:
	var d := B.part(parent, B.mesh("food_drip", func(): return Kit.ellipsoid(Vector3(0.05, 0.07, 0.05),
			func(t: float) -> float: return lerpf(1.0, 0.35, t * t))), mat, at, Basis(Vector3.RIGHT, PI * 0.5))
	r.call("add_motion", d, "bob", 0.04, 1.6, phase)


## The race's food item, scaled up as a herd animal or a stored piece.
static func item(parent: Node3D, race: String, at: Vector3, s: float, yaw := 0.0) -> MeshInstance3D:
	return B.part(parent, Food.cargo_mesh(race), Food.cargo_mat(race), at, Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s))


## Hex cells (termite beds, wasp comb): a 6-sided lathe cup.
static func hex_cell(parent: Node3D, at: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	return B.part(parent, B.mesh("food_hex_%s_%s" % [r, h], func(): return Kit.lathe(PackedVector2Array([Vector2(r, 0),
			Vector2(r, h), Vector2(r * 0.8, h), Vector2(r * 0.8, h * 0.3), Vector2(0, h * 0.3)]), 6, 0.0, 1)), mat, at,
			Basis(Vector3.UP, PI / 6.0))


## Positions of a hex grid of `rings` rings around the origin, spacing `d`.
static func hex_grid(rings: int, d: float) -> PackedVector3Array:
	var out := PackedVector3Array([Vector3.ZERO])
	for ring in range(1, rings + 1):
		for side in 6:
			var a := float(side) / 6.0 * TAU
			var b := float(side + 2) / 6.0 * TAU
			for k in ring:
				var p := Vector3(cos(a), 0, sin(a)) * ring * d + Vector3(cos(b), 0, sin(b)) * k * d
				out.append(p)
	return out


## A swarm of tiny flies circling a point (one spinning node).
static func flies(r: Node3D, parent: Node3D, at: Vector3, count: int, radius: float, seed_value: int) -> void:
	var hub := Node3D.new()
	hub.position = at
	parent.add_child(hub)
	var m := Mat.chitin(Color(0.05, 0.05, 0.06), Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.8})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var a := float(i) / count * TAU
		B.part(hub, B.mesh("food_fly", func(): return Kit.ellipsoid(Vector3(0.025, 0.02, 0.04))), m,
				Vector3(cos(a) * radius, rng.randf_range(-0.12, 0.12), sin(a) * radius), Basis(Vector3.UP, -a))
	r.call("add_motion", hub, "spin", 0.0, 2.6 + rng.randf(), rng.randf() * TAU)
