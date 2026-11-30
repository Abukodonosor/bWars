## Faction materials for building_kit.gd.
extends "res://scripts/models/buildings/building_kit/kit_recipes.gd"


# --- materials ---

## Packed earth in the species' colour: scorched sooty clay with ember
## glints for red ants, sandy ochre for yellow ants.
static func soil(dark := false) -> ShaderMaterial:
	var c: Color = DIRT_DARK if dark else DIRT
	var extra := {"mottle_scale": 3.0, "mottling": 0.35, "pitting": 0.3, "pit_scale": 30.0}
	match species:
		"red_ants":
			c = Color(0.3, 0.13, 0.08) if not dark else Color(0.18, 0.08, 0.05)
			extra.merge({"mottling": 0.55, "emission_color": EMBER, "fresnel_glow": 0.12}, true)
		"yellow_ants":
			c = Color(0.62, 0.48, 0.25) if not dark else Color(0.5, 0.37, 0.18)
	return Mat.matte(c, extra)


## The building's main light colour: amber (ants), ember (red), sulphur
## (yellow), violet (spiders).
static func main_glow() -> Color:
	match species:
		"red_ants": return EMBER
		"yellow_ants": return SULPHUR
		"spiders": return VIOLET
	return AMBER


## Amber resin: glossy, translucent, faintly lit.
static func resin(energy := 0.25) -> ShaderMaterial:
	var c := main_glow()
	return Mat.glow(c, energy, {"base_color": c.darkened(0.35), "translucency": 0.9, "roughness": 0.15,
		"clearcoat": 1.0, "fresnel_glow": 0.6})


static func bone() -> ShaderMaterial:
	return Mat.matte(BONE, {"roughness": 0.6, "rim": 0.3, "mottling": 0.2, "mottle_scale": 9.0, "pitting": 0.2,
		"pit_scale": 30.0, "translucency": 0.3})


static func basalt() -> ShaderMaterial:
	return Mat.chitin(BASALT, Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.6, "pitting": 0.35, "pit_scale": 18.0,
		"rim": 0.25, "mottling": 0.2})


## Team-coloured silk (spider banners, thread accents).
static func team_silk(team: Color) -> ShaderMaterial:
	return Mat.matte(Color(0.8, 0.8, 0.85), {"team_mix": 0.85, "team_color": team, "translucency": 0.6, "rim": 0.45,
		"roughness": 0.7, "fuzz": 0.3})


static func wood() -> ShaderMaterial:
	return Mat.matte(WOOD, {"roughness": 0.8, "band_freq": 14.0, "band_axis": Vector3(0, 1, 0), "band_strength": 0.2,
		"mottling": 0.3, "mottle_scale": 20.0, "rim": 0.3})


static func needles() -> ShaderMaterial:
	return Mat.matte(Color(0.42, 0.28, 0.14), {"roughness": 0.75, "mottling": 0.4, "mottle_scale": 25.0,
		"rim": 0.3, "rim_tint": 0.7, "translucency": 0.3})


static func hole() -> ShaderMaterial:
	return Mat.matte(HOLE, {"rim": 0.0, "paint_gradient": 0.0})


static func stone() -> ShaderMaterial:
	return Mat.matte(STONE, {"mottle_scale": 2.5, "mottling": 0.35, "rim": 0.3, "pitting": 0.3, "pit_scale": 26.0})


static func silk() -> ShaderMaterial:
	return Mat.matte(SILK.darkened(0.18), {"rim": 0.25, "rim_tint": 0.3, "mottling": 0.15, "paint_gradient": 0.35,
		"roughness": 0.75, "translucency": 0.3, "fuzz": 0.2, "fuzz_color": Color(0.9, 0.9, 0.95)})


static func silk_sheet() -> ShaderMaterial:
	if _silk_sheet_mat == null:
		_silk_sheet_mat = ShaderMaterial.new()
		_silk_sheet_mat.shader = preload("res://assets/shaders/silk.gdshader")
	return _silk_sheet_mat


static func chitin(team: Color, spider := false) -> ShaderMaterial:
	return Mat.chitin(SPIDER_CHITIN if spider else CHITIN, team, 0.0, {"roughness": 0.4, "clearcoat": 0.8,
		"clearcoat_roughness": 0.15, "pitting": 0.3, "pit_scale": 25.0, "rim": 0.25})


## Team-coloured lacquered chitin for accents.
static func team_plate(team: Color) -> ShaderMaterial:
	return Mat.chitin(Color(0.3, 0.2, 0.1), team, 0.9, {"rim": 0.35, "roughness": 0.35, "clearcoat": 0.8,
		"pitting": 0.2, "pit_scale": 30.0})


static func wax() -> ShaderMaterial:
	return Mat.chitin(WAX.darkened(0.15), Color.WHITE, 0.0, {"roughness": 0.4, "clearcoat": 0.5, "clearcoat_roughness": 0.2,
		"translucency": 0.25, "mottling": 0.15, "mottle_scale": 8.0, "rim": 0.15, "rim_tint": 0.8})


static func glow(color: Color, energy := 1.6) -> ShaderMaterial:
	return Mat.glow(color, energy, {"translucency": 0.6})


## Translucent glowing sac (venom bladders, brood pods, eggs).
static func sac(color: Color, base: Color, energy := 0.5) -> ShaderMaterial:
	return Mat.glow(color, energy, {"base_color": base, "fresnel_glow": 1.4, "roughness": 0.25, "clearcoat": 1.0,
		"translucency": 0.9, "mottling": 0.2, "mottle_scale": 6.0})
