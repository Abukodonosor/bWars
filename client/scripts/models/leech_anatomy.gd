## Leech body plan (PLACEHOLDER for a future leech faction hero): a long,
## flattened, ringed body with an oral sucker in front and a big caudal
## sucker behind, team stripes along the back. No legs: it creeps.
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")
const Rig := preload("res://scripts/models/insect_rig.gd")
const SkinB := preload("res://scripts/models/skin_builder.gd")
const I := preload("res://scripts/models/insect_builder.gd")


static func build(spec: Dictionary, team: Color) -> Node3D:
	var tmpl: Dictionary = I._templates.get("leech", {})
	if tmpl.is_empty():
		tmpl = _template()
		I._templates["leech"] = tmpl
	var mats := {
		"body": I._chitin(Color(0.14, 0.17, 0.1), team, {"clearcoat": 1.0, "clearcoat_roughness": 0.02, "roughness": 0.2,
			"pitting": 0.0, "translucency": 0.5, "band_freq": 22.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.25,
			"team_plate_mix": 0.8, "mottling": 0.3, "mottle_scale": 12.0}),
		"dark": I._chitin(Color(0.08, 0.05, 0.05), team, {"roughness": 0.3, "clearcoat": 1.0}),
		"eye": I._eye(team, 1.2),
	}
	var root := I._instance(spec, tmpl, mats)
	var rig := root as Rig
	rig.melee_style = "bite"
	rig.default_kind = "melee"
	rig.bob_amp = 0.03
	rig.attack_anim = str(spec.get("attack_anim", ""))
	rig.finalize()
	return root


static func _template() -> Dictionary:
	var b := SkinB.new()
	var body := b.bone("Body", 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0)))
	var spine := PackedVector3Array()
	var rx := PackedFloat32Array()
	var ry := PackedFloat32Array()
	for i in 9:
		var t := float(i) / 8.0
		spine.append(Vector3(sin(t * PI * 1.5) * 0.05, 0.0, lerpf(-0.45, 0.1, t)))
		rx.append(0.06 + 0.16 * sin(t * PI * 0.9 + 0.2))
		ry.append(0.04 + 0.07 * sin(t * PI * 0.9 + 0.2))
	b.add(body, I._cached("leech_front", func() -> Mesh:
		return Kit.paint_plate(Kit.loft(spine, rx, ry, 16, 3), func(p: Vector3) -> float:
			return smoothstep(0.03, 0.07, p.y) * (1.0 - smoothstep(0.02, 0.04, absf(absf(p.x) - 0.07))))), "body")
	var abd := b.bone("Abdomen", body, Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 0.1)))
	var tail := PackedVector3Array()
	var tx := PackedFloat32Array()
	var ty := PackedFloat32Array()
	for i in 7:
		var t := float(i) / 6.0
		tail.append(Vector3(-sin(t * PI) * 0.06, -0.01 * t, lerpf(0.0, 0.5, t)))
		tx.append(0.2 - 0.1 * t)
		ty.append(0.1 - 0.05 * t)
	b.add(abd, I._cached("leech_tail", func() -> Mesh: return Kit.paint_plate(Kit.loft(tail, tx, ty, 16, 3), func(p: Vector3) -> float:
			return smoothstep(0.03, 0.07, p.y) * (1.0 - smoothstep(0.02, 0.04, absf(absf(p.x) - 0.07))))), "body")
	b.add(abd, I._cached("leech_sucker", func() -> Mesh: return Kit.ellipsoid(Vector3(0.14, 0.04, 0.14), Callable(), 0.5, 12, 14)), "dark",
			Transform3D(Basis.IDENTITY, Vector3(0, -0.06, 0.55)))
	var head := b.bone("Head", body, Transform3D(Basis.IDENTITY, Vector3(0, 0.0, -0.45)))
	b.add(head, I._cached("leech_mouth", func() -> Mesh: return Kit.ellipsoid(Vector3(0.07, 0.05, 0.08), Callable(), 0.5, 10, 12)), "dark",
			Transform3D(Basis.IDENTITY, Vector3(0, -0.01, -0.05)))
	for i in 5:
		for sx in [-1.0, 1.0]:
			b.add(head, I._cached("leech_eye", func() -> Mesh: return Kit.ellipsoid(Vector3.ONE * 0.012, Callable(), 1.0, 5, 6)), "eye",
					Transform3D(Basis.IDENTITY, Vector3(sx * (0.015 + i * 0.008), 0.04, -0.02 + i * 0.02)))
	var tmpl := b.commit()
	tmpl.rig = {"body": body, "head": head, "abdomen": abd, "mandibles": [], "antennae": [], "funiculi": [], "legs": []}
	return tmpl
