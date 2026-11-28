## Termite props that are unit-data ids but not creatures (built by
## model_registry_termites.gd as prop_anim.gd roots, like the centipede
## ground effects): pupae (silk-wrapped ovals on a clay cradle, a slow
## breathing pulse and a glowing seam where the adult will break out) and
## the Mud Mason's flammable mud and resin pools.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Prop := preload("res://scripts/models/prop_anim.gd")

const CLAY := Color(0.46, 0.3, 0.18)
## kind -> [silk tint, seam glow, length factor].
const COCOONS := {
	"wasp": [Color(0.86, 0.78, 0.7), Color(1.0, 0.25, 0.15), 1.0],
	"moth": [Color(0.9, 0.88, 0.76), Color(0.75, 0.95, 1.0), 1.15],
	"beetle": [Color(0.62, 0.5, 0.36), Color(1.0, 0.6, 0.2), 0.9],
	# Wasp comb cells (docs/WASPS.md): grey paper and dauber clay.
	"paper": [Color(0.66, 0.64, 0.6), Color(1.0, 0.7, 0.2), 1.0],
	"clay": [Color(0.5, 0.36, 0.22), Color(1.0, 0.45, 0.1), 1.1],
}
## kind -> [surface colour, sheen glow].
const POOLS := {"mud": [Color(0.3, 0.2, 0.12), Color(0.6, 0.4, 0.2)], "resin": [Color(0.62, 0.38, 0.1), Color(1.0, 0.6, 0.15)],
	"oil": [Color(0.12, 0.1, 0.06), Color(0.6, 0.5, 0.2)], "paper": [Color(0.7, 0.68, 0.62), Color(0.9, 0.85, 0.7)],
	"venom": [Color(0.3, 0.42, 0.1), Color(0.75, 1.0, 0.2)]}


static func _root(name: String, size: float) -> Prop:
	var r := Prop.new()
	r.name = name
	r.scale = Vector3.ONE * size
	r.body = Node3D.new()
	r.body.name = "Body"
	r.add_child(r.body)
	return r


static func silk(tint: Color) -> ShaderMaterial:
	return Mat.matte(tint, {"roughness": 0.75, "mottling": 0.35, "mottle_scale": 18.0, "translucency": 0.5,
		"band_freq": 30.0, "band_axis": Vector3(0, 1, 0), "band_strength": 0.3, "band_color": tint.darkened(0.25),
		"rim": 0.35})


## A pupa lying on its side in a clay cradle, team-tinted silk ties.
static func cocoon(kind: String, team: Color, size := 1.0) -> Node3D:
	var c: Array = COCOONS.get(kind, COCOONS["wasp"])
	var r := _root("TermitePupa_%s" % kind, size)
	var b := r.body
	var clay := Mat.matte(CLAY, {"mottling": 0.5, "pitting": 0.4, "pit_scale": 22.0, "rim": 0.2})
	B.part(b, B.mesh("termite_cradle", func(): return Kit.lathe(PackedVector2Array([Vector2(0.62, 0), Vector2(0.6, 0.06),
			Vector2(0.45, 0.12), Vector2(0, 0.1)]), 16, 0.12, 7)), clay, Vector3.ZERO)
	var shell := Node3D.new()
	shell.position = Vector3(0, 0.34, 0)
	shell.rotation = Vector3(PI / 2.0, 0, 0)
	b.add_child(shell)
	var length: float = 0.5 * float(c[2])
	B.cocoon(shell, Vector3.ZERO, 0.28, length, silk(c[0]))
	# Silk ties in team colour and a seam that glows like the adult inside.
	for k in 3:
		var ring := B.part(shell, B.mesh("termite_tie_%s" % kind, func(): return Kit.ellipsoid(Vector3(0.3, 0.03, 0.3))),
				B.team_silk(team), Vector3(0, (k - 1) * length * 0.55, 0))
		ring.scale = Vector3.ONE * (1.0 - absf(k - 1) * 0.12)
	var seam := B.part(shell, B.mesh("termite_seam", func(): return Kit.ellipsoid(Vector3(0.03, 0.4, 0.05))),
			B.glow(c[1], 1.4), Vector3(0, 0, 0.26))
	r.add_motion(shell, "pulse", 0.04, 0.6, 0.0)
	r.add_motion(seam, "pulse", 0.25, 1.2, 1.0)
	return r


## A flat flammable puddle (radius 2, like the resin pool) with bubbles.
static func pool(kind: String, _team: Color, size := 1.0) -> Node3D:
	var p: Array = POOLS.get(kind, POOLS["mud"])
	var r := _root("TermitePool_%s" % kind, size)
	var b := r.body
	var surf := Mat.matte(p[0], {"roughness": 0.15 if kind == "resin" else 0.55, "clearcoat": 1.0, "mottling": 0.5,
		"mottle_scale": 6.0, "translucency": 0.4 if kind == "resin" else 0.0, "rim": 0.3})
	B.part(b, B.mesh("termite_pool_%s" % kind, func(): return Kit.lathe(PackedVector2Array([Vector2(2.0, 0),
			Vector2(1.85, 0.04), Vector2(1.1, 0.07), Vector2(0, 0.08)]), 24, 0.3, 17 if kind == "mud" else 29)), surf,
			Vector3.ZERO)
	for k in 7:
		var a := k * 1.7
		var bub := B.part(b, B.mesh("termite_bub_%s" % kind, func(): return Kit.ellipsoid(Vector3(0.12, 0.06, 0.12))),
				B.glow(p[1], 0.3) if kind == "resin" else surf, Vector3(cos(a) * (0.3 + k * 0.2), 0.07, sin(a) * (0.3 + k * 0.2)))
		r.add_motion(bub, "pulse", 0.2, 0.8, k)
	return r
