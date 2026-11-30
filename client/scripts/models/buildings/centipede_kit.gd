## Centipede Swarm building parts (docs/CENTIPEDES.md "Buildings"): chitin
## rings, rot and fungus. Forms are long, low and curved (arches, coils,
## tunnels), never domes (ants) or tents (spiders). Team colour goes on the
## chitin ring bands. Glows: bioluminescent green-cyan, venom orange-red,
## spore pale gold. Built on building_kit.gd (same Prop root, stages and
## materials pipeline); only the faction look lives here.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")

const BIO := Color("5cffb0")
const VENOM := Color("ff7a2f")
const SPORE := Color("e8d26a")
const RING := Color(0.1, 0.09, 0.08)
const ROT := Color(0.26, 0.19, 0.13)


## Building root with the Swarm's scaffold (curved chitin ribs over a heap
## of mulch) in place of the generic twig cone.
static func root(node_name: String, size: float) -> Prop:
	var r := B.root(node_name, size, "centipedes")
	for c in r.scaffold.get_children():
		r.scaffold.remove_child(c)
		c.free()
	for i in 5:
		B.part(r.scaffold, B.mesh("cent_scaf_rib", func(): return _arc(1.5, 1.6, 0.06, 9)), B.wood(), Vector3.ZERO,
				Basis(Vector3.UP, float(i) / 5.0 * PI))
	B.part(r.scaffold, B.mesh("cent_scaf_heap", func(): return Kit.lathe(PackedVector2Array([Vector2(1.5, 0), Vector2(1.1, 0.2),
			Vector2(0.4, 0.35), Vector2(0, 0.36)]), 18, 0.3, 21)), mulch(), Vector3.ZERO)
	return r


# --- materials ---

## Dark glossy chitin of the ring plates.
static func ring() -> ShaderMaterial:
	return Mat.chitin(RING, Color.WHITE, 0.0, {"roughness": 0.25, "clearcoat": 1.0, "clearcoat_roughness": 0.06,
		"pitting": 0.25, "pit_scale": 30.0, "rim": 0.3, "striae": 0.25, "striae_freq": 40.0})


## Team-coloured ring band.
static func band(team: Color) -> ShaderMaterial:
	return Mat.chitin(Color(0.2, 0.15, 0.1), team, 0.85, {"roughness": 0.3, "clearcoat": 0.9, "rim": 0.35, "pitting": 0.15})


## Wet rotting wood.
static func rot() -> ShaderMaterial:
	return Mat.matte(ROT, {"mottling": 0.55, "mottle_scale": 6.0, "pitting": 0.4, "pit_scale": 18.0, "clearcoat": 0.3,
		"clearcoat_roughness": 0.4, "striae": 0.5, "striae_freq": 25.0})


static func mulch() -> ShaderMaterial:
	return Mat.matte(Color(0.2, 0.15, 0.1), {"mottling": 0.6, "mottle_scale": 9.0, "pitting": 0.4})


## Pale coral-like fungus with a faint inner glow.
static func fungus(glow_c := BIO) -> ShaderMaterial:
	return Mat.matte(Color(0.84, 0.8, 0.68), {"translucency": 0.6, "mottling": 0.35, "mottle_scale": 20.0,
		"emission_color": glow_c, "fresnel_glow": 0.35, "rim": 0.5, "rim_tint": 0.8})


static func slime() -> ShaderMaterial:
	return Mat.chitin(Color(0.75, 0.85, 0.8), Color.WHITE, 0.0, {"roughness": 0.03, "clearcoat": 1.0, "translucency": 0.85,
		"specular": 1.0, "emission_color": BIO, "fresnel_glow": 0.3, "pitting": 0.0})


static func bone() -> ShaderMaterial:
	return B.bone()


# --- parts ---

## Upright half-circle arc in the XY plane from (-r, 0) to (r, 0), peak h.
static func _arc(r: float, h: float, tube_r: float, n: int) -> ArrayMesh:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	for k in n + 1:
		var a := float(k) / n * PI
		pts.append(Vector3(-cos(a) * r, sin(a) * h, 0))
		rs.append(tube_r)
	return Kit.tube(pts, rs, 6, 0.8, false, false)


## Segmented chitin arch: a chain of ring plates along a half-ellipse from
## (-r,0) to (r,0) in the arch's XY plane, every `band_every`-th plate in
## team colour, a leg spike under each plate. Rotated by `yaw` at `at`.
static func arch(parent: Node3D, at: Vector3, yaw: float, r: float, h: float, thick: float, plates: int, team: Color,
		band_every := 3, tilt := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
	var plate := B.mesh("cent_plate_%s" % thick, func(): return Kit.ellipsoid(Vector3(thick * 1.25, thick, thick * 0.9),
			func(t: float) -> float: return pow(sin(t * PI), 0.35), 0.55, 8, 12))
	var spike := B.mesh("cent_plate_spike_%s" % thick, func(): return Kit.tube(PackedVector3Array([Vector3.ZERO,
			Vector3(0, -thick * 0.8, thick * 0.6), Vector3(0, -thick * 1.6, thick * 0.7)]), PackedFloat32Array([thick * 0.25, thick * 0.12, 0.004]), 5))
	var ring_m := ring()
	var band_m := band(team)
	for k in plates:
		var a := (float(k) + 0.5) / plates * PI
		var p := Vector3(-cos(a) * r, sin(a) * h, 0)
		var tangent := Vector3(sin(a) * r, cos(a) * h, 0).normalized()
		# Plate's local +Z along the arch, +Y outward.
		var outward := Vector3(-cos(a) * h, sin(a) * r, 0).normalized()
		var pb := Basis(outward.cross(tangent), outward, tangent)
		var mat := band_m if band_every > 0 and k % band_every == band_every - 1 else ring_m
		B.part(parent, plate, mat, at + basis * p, basis * pb)
		B.part(parent, spike, ring_m, at + basis * (p - outward * thick * 0.5), basis * pb * Basis(Vector3.UP, PI * 0.5))


## Fungus cluster: a few coral fingers or caps around `at`.
static func fungus_tuft(parent: Node3D, at: Vector3, count: int, height: float, seed_value: int, glow_c := BIO) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mat := fungus(glow_c)
	for i in count:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, height * 0.6)
		var hh := height * rng.randf_range(0.5, 1.0)
		var bend := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)) * hh
		B.part(parent, B.mesh("cent_coral_%d_%s" % [i % 3, snappedf(hh, 0.05)], func(): return Kit.tube(PackedVector3Array([Vector3.ZERO,
				Vector3(0, hh * 0.5, 0) + bend * 0.3, Vector3(0, hh, 0) + bend]), PackedFloat32Array([hh * 0.12, hh * 0.08, hh * 0.1]), 6)),
				mat, at + Vector3(cos(a) * d, 0, sin(a) * d))


## Mycelium threads from `a` to `b`, glowing.
static func mycelium(parent: Node3D, a: Vector3, b: Vector3, sag := 0.05) -> void:
	var mid := a.lerp(b, 0.5) + Vector3(0, -sag, 0)
	var path := Kit.smooth_path(PackedVector3Array([a, mid, b]), PackedFloat32Array([0.018, 0.014, 0.018]), 4)
	B.part(parent, B.mesh("cent_myc_%s_%s" % [a, b], func(): return Kit.tube(path[0], path[1], 4, 0.95)), B.glow(BIO, 1.2), Vector3.ZERO)


## Hollow log stood on end (open at the top), knot holes optional.
static func log_stump(parent: Node3D, key: String, r: float, h: float, at := Vector3.ZERO) -> MeshInstance3D:
	return B.part(parent, B.mesh("cent_log_" + key, func(): return Kit.lathe(PackedVector2Array([Vector2(r * 1.15, 0), Vector2(r, h * 0.2),
			Vector2(r * 0.95, h * 0.7), Vector2(r * 0.9, h), Vector2(r * 0.7, h), Vector2(r * 0.68, h * 0.6)]), 18, 0.12, 31)), rot(), at)


## Shed centipede skin: a pale translucent husk of rings.
static func husk(parent: Node3D, at: Vector3, yaw: float, length: float, pitch := 0.0) -> void:
	var n := 7
	var mat := Mat.chitin(Color(0.75, 0.68, 0.52), Color.WHITE, 0.0, {"translucency": 0.8, "roughness": 0.4, "clearcoat": 0.5})
	for k in n:
		var t := float(k) / (n - 1)
		var rr := length * 0.08 * (1.0 - 0.4 * absf(t - 0.4))
		B.part(parent, B.mesh("cent_husk_%s_%d" % [length, k], func(): return Kit.ellipsoid(Vector3(rr * 1.2, rr * 0.7, length / n * 0.6),
				Callable(), 0.7, 6, 10)), mat, at + Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Vector3(0, 0, (t - 0.5) * length),
				Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch))
