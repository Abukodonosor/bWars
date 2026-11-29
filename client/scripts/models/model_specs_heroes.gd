## Model rows for the heroes that had none (faction, shared-pool and tavern
## heroes) and their hybrid and apex forms: one entry per hero, on the unit
## script closest to its insect ("base"), in its own colours; the hybrid is
## larger and armoured, the apex larger still and crowned. Read by
## model_registry_races.gd.
extends RefCounted


static func _c(r: float, g: float, b: float) -> Color:
	return Color(r, g, b)


static func _ant(body: Color, glow: Color) -> Dictionary:
	return {"body": body, "head": body.darkened(0.3), "gaster": body.lightened(0.1), "leg": body.darkened(0.6),
		"seam": glow, "glow": glow}


static func _spi(body: Color, abd: Color, glow: Color) -> Dictionary:
	return {"body": body, "abdomen": abd, "leg": body.darkened(0.4), "band": abd.lightened(0.4),
		"fang": Color(0.85, 0.8, 0.7), "seam": glow, "glow": glow}


static func _fly(body: Color, abd: Color) -> Dictionary:
	return {"body": body, "abdomen": abd, "leg": body.darkened(0.5), "band": abd.darkened(0.6)}


## id -> [base script, scale, three attack anims, the base row's extra keys].
const ANT := ["queen_royal_strike", "queen_hybrid_slash", "queen_apex_slam"]
const SPI := ["matriarch_veil_strike", "matriarch_hybrid_lash", "matriarch_apex_crush"]
const FLY := ["bee_queen_sting", "bee_fighter_dive_sting", "queen_apex_slam"]


static func table() -> Dictionary:
	return {
		"hero_army_ant_marshal": ["ant_major", 1.8, ANT, {"palette": _ant(_c(0.4, 0.12, 0.08), _c(1.0, 0.3, 0.1)), "spikes": 2}],
		"hero_bullet_ant": ["ant_soldier", 1.7, ANT, {"palette": _ant(_c(0.38, 0.16, 0.06), _c(1.0, 0.45, 0.1))}],
		"hero_carpenter_warlord": ["ant_major", 1.9, ANT, {"palette": _ant(_c(0.08, 0.07, 0.07), _c(0.9, 0.7, 0.3)),
			"head_shape": "square"}],
		"hero_leafcutter_quartermaster": ["ant_soldier", 1.6, ANT, {"palette": _ant(_c(0.5, 0.26, 0.1), _c(0.5, 1.0, 0.3)),
			"egg_sac": true}],
		"hero_wood_ant_chemist": ["ant_spitter", 1.6, ANT, {"palette": _ant(_c(0.46, 0.18, 0.08), _c(0.8, 1.0, 0.3))}],
		"hero_antlion_trapper": ["ant_major", 1.7, ANT, {"palette": _ant(_c(0.6, 0.5, 0.32), _c(1.0, 0.8, 0.4)),
			"mandible": 2.2, "jaws": "blade"}],
		"hero_trapdoor_ambusher": ["spider_trapdoor", 1.8, SPI, {"palette": _spi(_c(0.24, 0.18, 0.12), _c(0.3, 0.22, 0.14),
			_c(1.0, 0.6, 0.2))}],
		"hero_tarantula_champion": ["spider_giant_tarantula", 2.5, SPI, {"palette": _spi(_c(0.3, 0.12, 0.08),
			_c(0.4, 0.16, 0.1), _c(1.0, 0.5, 0.2))}],
		"hero_orb_weaver_enchantress": ["spider_weaver", 1.8, SPI, {"palette": _spi(_c(0.3, 0.22, 0.4), _c(0.55, 0.4, 0.75),
			_c(0.8, 0.5, 1.0)), "pattern": "spots"}],
		"hero_mantis_assassin": ["spider_widow", 1.8, SPI, {"palette": _spi(_c(0.3, 0.5, 0.2), _c(0.4, 0.62, 0.26),
			_c(0.7, 1.0, 0.4)), "legs": [1.6, 1.2, 1.0, 1.2]}],
		"hero_mole_cricket_digger": ["spider_trapdoor", 1.7, SPI, {"palette": _spi(_c(0.36, 0.26, 0.16), _c(0.46, 0.34, 0.2),
			_c(0.9, 0.7, 0.4)), "hair": 2.0}],
		"hero_bombardier_artillerist": ["ant_bombardier_beetle", 1.9, ["bombardier_mortar", "bombardier_mortar",
			"queen_apex_slam"], {"shell": _c(0.1, 0.12, 0.2)}],
		"hero_hercules_titan": ["ant_rhino_beetle", 2.4, ["beetle_horn_toss", "beetle_horn_toss", "queen_apex_slam"],
			{"horn": 1.6, "shell": _c(0.35, 0.3, 0.14)}],
		"hero_scarab_sorcerer": ["ant_rhino_beetle", 1.9, ["beetle_horn_toss", "queen_hybrid_slash", "queen_apex_slam"],
			{"horn": 0.4, "shell": _c(0.1, 0.25, 0.3)}],
		"hero_dung_beetle_forager": ["ant_rhino_beetle", 1.8, ["beetle_horn_toss", "major_crush", "queen_apex_slam"],
			{"horn": 0.6, "shell": _c(0.2, 0.14, 0.08)}],
		"hero_queen_bee": ["centipede_lacewing", 1.8, FLY, {"colors": _fly(_c(0.3, 0.22, 0.08), _c(0.95, 0.75, 0.15)),
			"sting": 0.6}],
		"hero_royal_jelly_priestess": ["centipede_lacewing", 1.7, FLY, {"colors": _fly(_c(0.5, 0.42, 0.24), _c(1.0, 0.95, 0.6))}],
		"hero_bumblebee_bruiser": ["centipede_lacewing", 2.2, FLY, {"colors": _fly(_c(0.14, 0.1, 0.06), _c(0.95, 0.72, 0.2)),
			"thorax": Vector3(0.13, 0.12, 0.12), "plates": true}],
		"hero_wasp_executioner": ["centipede_lacewing", 1.9, FLY, {"colors": _fly(_c(0.12, 0.1, 0.06), _c(1.0, 0.8, 0.05)),
			"sting": 0.9, "jaws": 0.8}],
		"hero_giant_wasp_queen": ["centipede_lacewing", 2.3, FLY, {"colors": _fly(_c(0.36, 0.14, 0.05), _c(0.95, 0.6, 0.1)),
			"sting": 0.8, "horns": 2}],
		"hero_hornet_raider": ["centipede_lacewing", 2.0, FLY, {"colors": _fly(_c(0.42, 0.18, 0.06), _c(0.9, 0.5, 0.1)),
			"jaws": 0.7}],
		"hero_moth_illusionist": ["centipede_lacewing", 2.0, FLY, {"colors": _fly(_c(0.5, 0.46, 0.4), _c(0.7, 0.6, 0.5)),
			"wing": 0.8, "wing_w": 0.5, "wing_tint": _c(0.9, 0.85, 0.75), "wing_alpha": 0.8}],
	}


static func rows() -> Dictionary:
	var out := {}
	var t := table()
	for id: String in t:
		var e: Array = t[id]
		var base_row := {"base": e[0], "scale": e[1], "tier": 2, "attack_anim": e[2][0]}
		base_row.merge(e[3], true)
		out[id] = base_row
		var hybrid := base_row.duplicate(true)
		hybrid.merge({"scale": e[1] * 1.12, "tier": 3, "attack_anim": e[2][1], "spikes": 2}, true)
		out[id + "_hybrid"] = hybrid
		var apex := base_row.duplicate(true)
		apex.merge({"scale": e[1] * 1.3, "tier": 3, "attack_anim": e[2][2], "crown": true, "spikes": 3}, true)
		out[id + "_apex"] = apex
	return out
