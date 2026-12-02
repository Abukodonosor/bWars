## Ant body plans. One builder, driven by a rich spec, so every ant unit has
## its own silhouette: head shape and size, mandible style, thorax build,
## gaster style, leg proportions, spikes, wings, crown and tier armour.
##
## Spec keys (all optional, defaults = a plain worker):
##   head: Vector3 radii          head_shape: "heart"|"square"|"round"
##   mandible: length factor      jaws: "blade"|"sickle"|"crusher"
##   thorax: width factor         thorax_len: length factor
##   gaster: Vector3 radii        gaster_style: "plain"|"sac"|"stinger"|"physogastric"
##   glow: Color (sac/acid glow)  legs: length factor   leg_thick: factor
##   antenna: length factor       spikes: dorsal spike pairs   spike_len
##   tier: 1 plain, 2 team plates, 3 ornate (gold trim, crest, spikes)
##   wings: "none"|"stubs"|"folded"   crown: bool   egg_sac: bool
##   stance: body height          head_pitch: rest pitch (+ = raised)
##   species: "" | "red_ants" (spiky, ember rim glow) | "yellow_ants" (sleek)
##   palette: {body, head, gaster, leg} overrides
## Team colour lives on the armour plates (tier >= 2) and the pronotum.
extends "res://scripts/models/ant_anatomy/ant_body.gd"


static func build(spec: Dictionary, team: Color) -> Node3D:
	var sp := _with_species(spec)
	var key := "ant|" + I.shape_key(sp, SHAPE_KEYS)
	var tmpl: Dictionary = I._templates.get(key, {})
	if tmpl.is_empty():
		tmpl = _template(sp)
		I._templates[key] = tmpl
	var species: String = sp.get("species", "")
	var pal: Dictionary = FP.ant(species)
	pal.merge(sp.get("palette", {}), true)
	var ember := species == "red_ants"
	var sleek := species == "yellow_ants"
	var rim := {"emission_color": Color(1.0, 0.35, 0.08), "fresnel_glow": 0.35} if ember else {}
	var body_x := {"striae": 0.25, "striae_freq": 110.0, "pitting": 0.12 if sleek else 0.35}
	body_x.merge(rim, true)
	var head_x := {"striae": 0.35, "striae_freq": 140.0, "pitting": 0.12 if sleek else 0.35}
	head_x.merge(rim, true)
	var glow: Variant = sp.get("glow")
	var tier := T.tier_of(sp)
	var plate := T.plate(tier, pal.seam)
	var runes := T.plate(tier, pal.seam, true)
	body_x.merge(runes, true)
	head_x.merge(runes, true)
	var mats := {
		"body": I._chitin(pal.body, team, body_x),
		"head": I._chitin(pal.head, team, head_x),
		"gaster": I._chitin(pal.gaster, team, {"clearcoat": 1.0, "roughness": 0.28, "pitting": 0.15,
			"band_freq": 9.0 if pal.has("band") else 0.0, "band_axis": Vector3(0, 0, 1), "band_strength": 0.75,
			"band_color": pal.get("band", Color.BLACK)}.merged(plate, true)),
		"leg": I._chitin(pal.leg, team, T.mix({"translucency": 0.35, "pitting": 0.1}, T.joint())),
		"dark": I._chitin(pal.head.darkened(0.45), team, T.mix({"pitting": 0.0}, plate)),
		"eye": I._eye(team, (0.6 if ember else 0.25) * T.GLOW_GAIN[tier], T.pulse(tier)),
		"armor": I._chitin(pal.body.lerp(Color(0.2, 0.2, 0.22), 0.4), team, {"team_plate_mix": 0.9, "clearcoat": 1.0,
			"pitting": 0.15}.merged(runes, true)),
		"trim": I._chitin(GOLD, team, T.mix({"pitting": 0.0, "team_plate_mix": 0.0, "rim_tint": 0.9, "mottling": 0.05}, plate)),
		"egg": Mat.glow(Color(1.0, 0.92, 0.7), 0.25, {"base_color": Color(0.95, 0.9, 0.75), "translucency": 0.9,
			"roughness": 0.3, "skinned": true, "fresnel_glow": 0.8}),
		"wing": Mat.wing(Color(0.85, 0.85, 0.8), 0.35, 0.8),
	}
	if glow != null:
		# Acid / fire filled sac: lit from inside, veined.
		mats.gaster = Mat.glow(glow, 0.45 * T.GLOW_GAIN[tier], {"glow_pulse": T.PULSE[tier],"base_color": pal.gaster.lerp(glow, 0.6), "fresnel_glow": 1.6,
			"clearcoat": 1.0, "roughness": 0.2, "translucency": 0.9, "pitting": 0.0, "team_plate_mix": 0.85,
			"team_color": team, "skinned": true, "band_freq": 9.0, "band_axis": Vector3(1, 0.3, 0),
			"band_strength": 0.25, "band_color": glow.darkened(0.5)})
	if sp.get("gaster_style", "plain") == "physogastric":
		mats.gaster = Mat.glow(Color(1.0, 0.85, 0.6), 0.12, {"base_color": Color(0.9, 0.8, 0.62), "translucency": 0.9,
			"roughness": 0.35, "clearcoat": 0.6, "skinned": true, "team_plate_mix": 0.85, "team_color": team,
			"fresnel_glow": 0.5, "mottling": 0.2, "mottle_scale": 5.0})
	mats.merge(Alien.mats(team, str(sp.get("role_sac", ""))), true)
	var root := I._instance(sp, tmpl, mats)
	var rig := root as Rig
	var legs: float = sp.get("legs", 1.0)
	rig.stride = 0.42 * legs
	rig.step_height = 0.075 * legs
	rig.full_walk_speed = 0.45 * legs
	rig.melee_style = "bite"
	rig.ranged_style = "spray"
	rig.default_kind = "ranged" if glow != null else "melee"
	rig.mandible_open = 0.3 + 0.12 * float(sp.get("mandible", 1.0))
	rig.attack_anim = str(sp.get("attack_anim", ""))
	I.add_body_wings(rig, tmpl, mats.wing)
	rig.finalize()
	return root


## Species styling layered under the unit's own spec: red ants grow spikes,
## yellow ants are slimmer with longer legs and antennae.
static func _with_species(spec: Dictionary) -> Dictionary:
	var sp := spec.duplicate()
	# Alien warriors: every leg carries spines (reference image).
	sp.leg_spines = maxi(int(sp.get("leg_spines", 0)), 2)
	match sp.get("species", ""):
		"red_ants":
			# Aggressive: dorsal spikes, back-swept head horns, a broader
			# thorax and spiny legs.
			sp.spikes = maxi(int(sp.get("spikes", 0)), 2)
			sp.spike_len = maxf(float(sp.get("spike_len", 0.0)), 0.1)
			sp.thorax = float(sp.get("thorax", 1.0)) * 1.15
			sp.head_horns = true
			sp.leg_spines = 2
		"yellow_ants":
			sp.thorax = float(sp.get("thorax", 1.0)) * 0.85
			sp.legs = float(sp.get("legs", 1.0)) * 1.15
			sp.antenna = float(sp.get("antenna", 1.0)) * 1.2
			sp.gaster = (sp.get("gaster", Vector3(0.21, 0.18, 0.27)) as Vector3) * Vector3(0.88, 0.88, 1.05)
	return sp

