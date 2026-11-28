## Model rows for the centipede extras and the shared-pool heroes
## (docs/HEROES.md): centipede rows reuse a parked unit script's SPEC
## ("base") with overrides, in the sickly green and rust of
## docs/ART_DIRECTION.md; shared heroes sit on the beetle, ant and winged
## anatomies. Read by model_registry_races.gd.
extends RefCounted

const SICK := {"body": Color(0.32, 0.4, 0.12), "head": Color(0.5, 0.2, 0.07), "tail": Color(0.55, 0.22, 0.06),
	"leg": Color(0.6, 0.36, 0.12), "plate": Color(0.24, 0.3, 0.08)}
const RUST := {"body": Color(0.45, 0.2, 0.07), "head": Color(0.3, 0.38, 0.1), "tail": Color(0.4, 0.46, 0.12),
	"leg": Color(0.65, 0.42, 0.15), "plate": Color(0.35, 0.15, 0.05)}


static func cent(base: String, scale: float, colors: Dictionary, extra := {}) -> Dictionary:
	var s := {"base": base, "scale": scale, "colors": colors, "tier": 3}
	s.merge(extra, true)
	return s


static func beetle(scale: float, shell: Color, horn: float, anim := "beetle_horn_toss") -> Dictionary:
	return {"kind": "beetle", "attack_anim": anim, "scale": scale, "tier": 3, "horn": horn, "shell": shell}


static func rows() -> Dictionary:
	var out := {
		"centipede_super_leviathan": cent("centipede_leviathan", 2.6, SICK, {"glow": Color(0.75, 1.0, 0.25)}),
	}
	var heroes := {
		"hero_house_centipede_bladedancer": ["centipede_scutigera", 1.5, RUST],
		"hero_venom_lord": ["centipede_redhead", 1.6, SICK],
		"hero_millipede_bulwark": ["centipede_armored_millipede", 1.5, RUST],
		"hero_stone_burrower": ["centipede_lithobius", 1.5, SICK],
		"hero_symbiote_mother": ["centipede_symbiote_medic", 1.7, SICK],
	}
	for id: String in heroes:
		var r: Array = heroes[id]
		out[id] = cent(r[0], r[1], r[2])
		out[id + "_hybrid"] = cent(r[0], r[1] * 1.15, r[2], {"glow": Color(0.8, 1.0, 0.3)})
		out[id + "_apex"] = cent(r[0], r[1] * 1.35, r[2], {"glow": Color(1.0, 0.55, 0.15)})
	var shared := {
		"hero_stag_beetle_king": beetle(1.9, Color(0.22, 0.12, 0.06), 1.2),
		"hero_ladybug_warden": beetle(1.6, Color(0.75, 0.1, 0.06), 0.2),
		"hero_firefly_sage": beetle(1.5, Color(0.18, 0.14, 0.08), 0.3, "jelly_sac_squeeze"),
		"hero_earwig_duelist": {"kind": "ant", "attack_anim": "soldier_bite", "scale": 1.7, "tier": 3, "jaws": "sickle",
			"mandible": 1.6, "palette": {"body": Color(0.3, 0.16, 0.08), "head": Color(0.2, 0.1, 0.05),
			"gaster": Color(0.36, 0.2, 0.1), "leg": Color(0.6, 0.45, 0.25)}, "gaster": Vector3(0.16, 0.13, 0.42)},
		"hero_dragonfly_skyhunter": {"kind": "lacewing", "attack_anim": "bee_fighter_dive_sting", "scale": 1.6, "tier": 3,
			"thorax": Vector3(0.07, 0.065, 0.1), "abdomen": Vector3(0.04, 0.04, 0.5), "abd_segs": 8,
			"head": Vector3(0.08, 0.075, 0.07), "eye": 1.2, "wing": 0.8, "wing_w": 0.18, "hind": 1.0, "antenna": 0.2,
			"wing_alpha": 0.35, "wing_tint": Color(0.7, 0.9, 1.0), "colors": {"body": Color(0.1, 0.4, 0.45),
			"abdomen": Color(0.12, 0.5, 0.55), "leg": Color(0.2, 0.2, 0.2), "band": Color(0.05, 0.1, 0.12)}},
	}
	for id: String in shared:
		var s: Dictionary = shared[id]
		out[id] = s
		var h: Dictionary = s.duplicate()
		h.scale = float(s.scale) * 1.12
		out[id + "_hybrid"] = h
		var a: Dictionary = s.duplicate()
		a.scale = float(s.scale) * 1.3
		out[id + "_apex"] = a
	return out


## Prop ids -> [builder, kind, size]; "extra" reuses a model_registry_extra
## static (the parked centipede pools).
const STATICS := {
	"centipede_slime_puddle": ["extra", "centipede_slime_pool", 1.0],
	"centipede_venom_puddle": ["extra", "centipede_venom_pool", 1.0],
	"centipede_spore_mine_trap": ["extra", "centipede_spore_mine", 1.0],
	"centipede_oil_slick": ["pool", "oil", 1.0],
}
