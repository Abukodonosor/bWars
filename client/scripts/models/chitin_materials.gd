## Material factory for the procedural models: every surface is the chitin
## shader with different uniforms, so the whole roster shares one look and one
## shader compile.
extends RefCounted

const CHITIN := preload("res://assets/shaders/chitin.gdshader")

## Shared per-(params) cache: hundreds of units of the same kind and team must
## not each allocate their own material (keeps draw-call batching possible).
static var _cache: Dictionary = {}


## Glossy chitin. `team_mix` > 0 blends toward the team colour.
static func chitin(base: Color, team: Color, team_mix := 0.0, extra := {}) -> ShaderMaterial:
	var params := {
		"base_color": base, "team_color": team, "team_mix": team_mix,
	}
	params.merge(extra, true)
	return _material(params)


## Matte organic stuff: dirt, silk, leaves. No clearcoat, weaker rim.
static func matte(base: Color, extra := {}) -> ShaderMaterial:
	var params := {
		"base_color": base, "roughness": 0.85, "specular": 0.25, "clearcoat": 0.0,
		"rim": 0.25, "mottling": 0.3, "paint_gradient": 0.45,
	}
	params.merge(extra, true)
	return _material(params)


## Emissive glow (eyes, crystals, team gems).
static func glow(color: Color, energy := 2.0, extra := {}) -> ShaderMaterial:
	var params := {
		"base_color": color.darkened(0.3), "roughness": 0.15, "specular": 0.9, "clearcoat": 1.0,
		"emission_color": color, "emission_energy": energy, "fresnel_glow": energy * 0.8,
		"mottling": 0.05, "rim": 0.3,
	}
	params.merge(extra, true)
	return _material(params)


static func _material(params: Dictionary) -> ShaderMaterial:
	var key := str(params)
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = CHITIN
	for k: String in params:
		if k != "team_glow":   # bookkeeping flag for retint(), not a uniform
			m.set_shader_parameter(k, params[k])
	m.set_meta("params", params)
	_cache[key] = m
	return m


## Re-points every team-tinted surface under `root` at the material for
## `team`: material overrides (node-built props) and per-surface overrides
## (skinned units). Untinted surfaces keep their shared material.
static func retint(root: Node, team: Color) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var m := _retinted(inst.material_override, team)
		if m != null:
			inst.material_override = m
		if inst.mesh == null:
			continue
		for s in inst.mesh.get_surface_count():
			m = _retinted(inst.get_surface_override_material(s), team)
			if m != null:
				inst.set_surface_override_material(s, m)


static func _retinted(mat: Material, team: Color) -> ShaderMaterial:
	var m := mat as ShaderMaterial
	if m == null or not m.has_meta("params"):
		return null
	var params: Dictionary = m.get_meta("params").duplicate()
	var glow_mode: String = params.get("team_glow", "")
	if float(params.get("team_mix", 0.0)) <= 0.0 and float(params.get("team_plate_mix", 0.0)) <= 0.0 \
			and glow_mode == "":
		return null
	params["team_color"] = team
	if glow_mode != "":
		params["emission_color"] = team
	if glow_mode == "full":
		params["base_color"] = team.darkened(0.3)
	return _material(params)


## Glow in the team colour (eyes, gems): retint() follows team changes.
## The "team_glow" flag is "full" (base and glow follow the team) or
## "emission" (only the glow does, e.g. silk egg sacs).
static func team_glow(team: Color, energy := 2.0) -> ShaderMaterial:
	return glow(team, energy, {"team_glow": "full"})


const WING := preload("res://assets/shaders/wing.gdshader")


## Translucent wing (or, with radial_fade > 0 and no veins, a flap-blur fan).
static func wing(tint: Color, alpha: float, veins := 0.6, radial_fade := 0.0) -> ShaderMaterial:
	var key := "wing|%s|%s|%s|%s" % [tint, alpha, veins, radial_fade]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = WING
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("vein_strength", veins)
	m.set_shader_parameter("radial_fade", radial_fade)
	_cache[key] = m
	return m
