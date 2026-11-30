## Each race's food, as workers carry it and as it pops on delivery:
## ants an aphid, spiders a silk-wrapped larva, termites a fungus bit,
## centipedes a bone chunk, wasps a nectar glob, parasites a blood drop.
## The drop-off itself shows a small puff and the food glyph rising in the
## race colour (insect_rig.play_work("drop") calls delivery()).
extends RefCounted

const Kit := preload("res://scripts/models/mesh_kit.gd")
const Mat := preload("res://scripts/models/chitin_materials.gd")

## race -> [look, base colour, glow colour]
const LOOKS := {
	"ants": ["aphid", Color(0.45, 0.75, 0.25), Color(0.7, 1.0, 0.35)],
	"spiders": ["larva", Color(0.92, 0.9, 0.84), Color(0.8, 0.7, 1.0)],
	"termites": ["fungus", Color(0.85, 0.82, 0.62), Color(0.75, 1.0, 0.45)],
	"centipedes": ["bone", Color(0.86, 0.8, 0.66), Color(0.45, 1.0, 0.6)],
	"wasps": ["nectar", Color(1.0, 0.72, 0.15), Color(1.0, 0.85, 0.3)],
	"parasites": ["blood", Color(0.6, 0.03, 0.04), Color(1.0, 0.15, 0.1)],
}
const PREFIX := {"ant_": "ants", "red_": "ants", "yellow_": "ants", "spider_": "spiders", "termite_": "termites",
	"centipede_": "centipedes", "wasp_": "wasps", "parasite_": "parasites"}

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func race_of(type_id: String) -> String:
	for p: String in PREFIX:
		if type_id.begins_with(p):
			return PREFIX[p]
	return ""


## Sets the rig's food look from its type id (model_library hook).
static func apply(rig: Node, type_id: String) -> void:
	var race := race_of(type_id)
	if rig != null and race != "" and "food_look" in rig:
		rig.set("food_look", race)


static func cargo_mesh(race: String) -> Mesh:
	var look: String = LOOKS[race][0]
	if not _meshes.has(look):
		_meshes[look] = _make(look)
	return _meshes[look]


static func cargo_mat(race: String, glow := false) -> Material:
	var key := race + ("_glow" if glow else "")
	if not _mats.has(key):
		var base: Color = LOOKS[race][1]
		if glow:
			_mats[key] = Mat.glow(LOOKS[race][2], 1.6, {"base_color": base, "translucency": 0.6})
		elif race in ["wasps", "parasites"]:
			_mats[key] = Mat.glow(LOOKS[race][2], 0.35, {"base_color": base, "roughness": 0.05, "clearcoat": 1.0,
				"translucency": 0.9})
		else:
			_mats[key] = Mat.chitin(base, Color.WHITE, 0.0, {"roughness": 0.4, "clearcoat": 0.5, "mottling": 0.3,
				"translucency": 0.4})
	return _mats[key]


static func _make(look: String) -> Mesh:
	# Limbs run along +X: turn them to point back and up (aphid cornicles).
	var back_up := Basis(Vector3.RIGHT, -0.6) * Basis(Vector3.UP, -PI * 0.5)
	match look:
		"aphid":   # plump pear body with two little cornicles
			return Kit.merge([[Kit.ellipsoid(Vector3(0.07, 0.06, 0.09), func(t: float) -> float: return 0.8 + 0.3 * t),
					Transform3D.IDENTITY],
				[Kit.limb(0.05, 0.012, 0.006), Transform3D(back_up, Vector3(0.03, 0.04, 0.05))],
				[Kit.limb(0.05, 0.012, 0.006), Transform3D(back_up, Vector3(-0.03, 0.04, 0.05))]])
		"larva":   # ribbed grub in a silk wrap
			return Kit.ellipsoid(Vector3(0.06, 0.06, 0.11), func(t: float) -> float: return 0.85 + 0.15 * sin(t * PI * 5.0))
		"fungus":  # a mushroom cap on a stub of comb
			return Kit.merge([[Kit.ellipsoid(Vector3(0.08, 0.04, 0.08)), Transform3D(Basis.IDENTITY, Vector3(0, 0.04, 0))],
				[Kit.limb(0.05, 0.03, 0.025), Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0, 0.02, 0))]])
		"bone":    # a knuckled bone chunk
			return Kit.tube(PackedVector3Array([Vector3(0, 0, -0.1), Vector3(0, 0.01, 0), Vector3(0, 0, 0.1)]),
					PackedFloat32Array([0.045, 0.025, 0.045]), 8)
		"nectar":  # a wobbling glob
			return Kit.ellipsoid(Vector3(0.075, 0.07, 0.08), func(t: float) -> float: return 0.9 + 0.1 * sin(t * PI * 3.0))
	# blood: a teardrop
	return Kit.ellipsoid(Vector3(0.06, 0.09, 0.06), func(t: float) -> float: return lerpf(1.0, 0.25, t * t))


## Delivery at the drop-off: a small puff and the food glyph rising and
## fading over the worker's head.
static func delivery(rig: Node3D) -> void:
	var race: String = rig.get("food_look")
	if race == "" or not rig.is_inside_tree():
		return
	var at := rig.global_position + Vector3(0, 0.5, 0)
	var Burst: GDScript = load("res://scripts/fx_burst.gd")
	var puff: Node3D = Burst.call("smoke", at, 0.12)
	if puff != null:
		rig.add_child(puff)
	var g := MeshInstance3D.new()
	g.name = "FoodGlyph"
	g.mesh = cargo_mesh(race)
	g.material_override = cargo_mat(race, true)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.top_level = true
	rig.add_child(g)
	g.global_position = at
	g.scale = Vector3.ONE * 2.2
	var tw := g.create_tween().set_parallel(true)
	tw.tween_property(g, "global_position:y", at.y + 0.9, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(g, "rotation:y", PI, 0.8)
	tw.tween_property(g, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.45)
	tw.chain().tween_callback(g.queue_free)
