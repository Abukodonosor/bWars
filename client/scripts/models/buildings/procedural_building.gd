## Builds a distinct building model from a spec row (procedural_specs.gd):
## the shape says what it does (tower = spire, house = cell cluster, forge =
## chimney, tunnel = hole with rim, wall = thorn wall ...), the palette says
## whose it is (bees wax, spiders stone and silk, ants soil and resin,
## neutral wood and stone), and the id seeds proportions and noise so two
## ids with the same shape still differ. Same conventions as the hand-made
## buildings: origin on the ground, entrance facing -Z, size 1.0 fills the
## default 2.0 footprint radius, root is a prop_anim.gd Prop.
extends RefCounted

const B := preload("res://scripts/models/buildings/building_kit.gd")
const Specs := preload("res://scripts/models/buildings/procedural_specs.gd")
const ShapesA := preload("res://scripts/models/buildings/procedural_shapes_a.gd")
const ShapesB := preload("res://scripts/models/buildings/procedural_shapes_b.gd")
const ShapesT := preload("res://scripts/models/buildings/procedural_shapes_termites.gd")
## One shape script per race (docs/building_identity.md), so no two races
## share a model script for the same role.
const RACE_SHAPES: Array[GDScript] = [
	preload("res://scripts/models/buildings/race_shapes_ants.gd"),
	preload("res://scripts/models/buildings/race_shapes_spiders.gd"),
	preload("res://scripts/models/buildings/race_shapes_termites.gd"),
	preload("res://scripts/models/buildings/race_shapes_centipedes.gd"),
	preload("res://scripts/models/buildings/race_shapes_wasps.gd"),
	preload("res://scripts/models/buildings/procedural_shapes_parasites.gd"),
	preload("res://scripts/models/buildings/procedural_shapes_parasites_b.gd"),
]

const PALETTE_GLOW := {"bees": Color("ffb347"), "spiders": Color("9b7bff"), "ants": Color("ff7a2a"),
	"centipedes": Color("5cffb0"), "termites": Color("ffb060"), "wasps": Color("ffb020"), "parasites": Color("ff2a1a"), "neutral": Color("e8c070")}


## `size` <= 0 uses the spec row's size.
static func build(id: String, team: Color, species := "", size := 0.0) -> Node3D:
	var spec := Specs.spec_for(id)
	var shape: String = spec[0]
	var palette: String = spec[1]
	var glow: Color = spec[2]
	if glow.a <= 0.0 and not Specs.has(id):
		glow = PALETTE_GLOW.get(palette, Color.WHITE)
	if size <= 0.0:
		size = float(spec[3])
	var faction := palette if palette in ["bees", "spiders"] else ("neutral" if palette == "neutral" else "ants")
	B.use_species(species if species != "" else ("spiders" if palette == "spiders" else ""))
	var r := B.root("Proc_%s" % id, size, faction)
	var ctx := {
		"id": id, "seed": absi(hash(id)) % 997, "team": team, "glow": glow, "palette": palette,
		"neutral": palette == "neutral", "main": main_mat(palette), "accent": accent_mat(palette, team),
		"trim": trim_mat(palette), "opts": spec[4] if spec.size() > 4 else {},
	}
	var shapes: GDScript = ShapesA if ShapesA.SHAPES.has(shape) else (ShapesT if ShapesT.SHAPES.has(shape) else ShapesB)
	for race: GDScript in RACE_SHAPES:
		if (race.get("SHAPES") as Array).has(shape):
			shapes = race
	shapes.call(shape, r, ctx)
	B.use_species("")
	r.set_meta("procedural_shape", shape)
	return r


## Main surface per faction palette.
static func main_mat(palette: String) -> Material:
	match palette:
		"bees": return B.wax()
		"spiders": return B.stone()
		"ants": return B.soil()
		"centipedes": return B.Mat.chitin(Color(0.26, 0.19, 0.13), Color.WHITE, 0.0, {"roughness": 0.5, "pitting": 0.35,
				"pit_scale": 20.0, "mottling": 0.4, "rim": 0.25})
		"termites": return B.Mat.matte(Color(0.55, 0.38, 0.24), {"mottle_scale": 4.0, "mottling": 0.55, "pitting": 0.45,
				"pit_scale": 26.0, "band_freq": 14.0, "band_axis": Vector3(0, 1, 0), "band_strength": 0.2, "rim": 0.25})
		"wasps": return B.Mat.matte(Color(0.6, 0.58, 0.54), {"mottle_scale": 5.0, "mottling": 0.45, "pitting": 0.2,
				"pit_scale": 30.0, "band_freq": 22.0, "band_axis": Vector3(0, 1, 0), "band_strength": 0.35, "rim": 0.25})
		"parasites": return B.Mat.matte(Color(0.74, 0.58, 0.56), {"translucency": 0.6, "roughness": 0.35, "clearcoat": 0.6,
				"mottle_scale": 7.0, "mottling": 0.45, "pitting": 0.15, "pit_scale": 34.0, "emission_color": Color(0.6, 0.05, 0.05),
				"fresnel_glow": 0.25, "rim": 0.45})
	return B.Mat.matte(Color(0.33, 0.27, 0.2), {"mottle_scale": 3.0, "mottling": 0.4, "pitting": 0.3, "pit_scale": 24.0,
			"rim": 0.25})


## Team-coloured accent; neutrals have no team, so they get bone.
static func accent_mat(palette: String, team: Color) -> Material:
	if palette == "neutral":
		return B.bone()
	return B.team_silk(team) if palette == "spiders" else B.team_plate(team)


## Secondary structural material (struts, rims, posts).
static func trim_mat(palette: String) -> Material:
	match palette:
		"bees": return B.Mat.matte(Color(0.42, 0.3, 0.16), {"roughness": 0.8, "mottling": 0.3, "rim": 0.2})
		"spiders": return B.bone()
		"centipedes": return B.basalt()
		"termites": return B.bone()
		"parasites": return B.Mat.chitin(Color(0.14, 0.08, 0.07), Color.WHITE, 0.0, {"metallic": 0.85, "roughness": 0.25,
				"clearcoat": 1.0, "pitting": 0.2, "rim": 0.4})
		"wasps": return B.Mat.matte(Color(0.75, 0.48, 0.1), {"roughness": 0.45, "mottling": 0.25, "rim": 0.3})
	return B.wood()
