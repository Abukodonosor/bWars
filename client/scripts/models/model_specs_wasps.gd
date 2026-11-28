## Wasp model rows (docs/WASPS.md, docs/ART_DIRECTION.md): amber, black and
## bone chitin with paper-grey accents. Ground castes use ant_anatomy with a
## stinger gaster and folded wings; flyers use winged_anatomy; the grub is
## a larva_anatomy worm. Read by model_registry_races.gd.
extends RefCounted

const AMBER := {"body": Color(0.86, 0.56, 0.12), "head": Color(0.08, 0.06, 0.04), "gaster": Color(0.9, 0.62, 0.14),
	"leg": Color(0.82, 0.76, 0.62)}
const PAPER := {"body": Color(0.6, 0.58, 0.54), "head": Color(0.1, 0.08, 0.06), "gaster": Color(0.86, 0.58, 0.14),
	"leg": Color(0.82, 0.76, 0.62)}
const DARK := {"body": Color(0.12, 0.08, 0.05), "head": Color(0.7, 0.42, 0.1), "gaster": Color(0.15, 0.1, 0.06),
	"leg": Color(0.75, 0.6, 0.3)}
const WING := Color(0.9, 0.78, 0.5)


static func fly(scale: float, tier: int, anim: String, body: Color, abdomen: Color, extra := {}) -> Dictionary:
	var s := {"kind": "lacewing", "attack_anim": anim, "scale": scale, "tier": tier, "air": true,
		"thorax": Vector3(0.07, 0.065, 0.1), "abdomen": Vector3(0.06, 0.055, 0.3), "abd_segs": 6,
		"head": Vector3(0.065, 0.06, 0.06), "eye": 0.8, "wing": 0.55, "wing_w": 0.3, "hind": 0.7, "sting": 0.18,
		"antenna": 0.6, "wing_tint": WING, "wing_alpha": 0.5, "plates": tier >= 2,
		"colors": {"body": body, "abdomen": abdomen, "leg": Color(0.82, 0.7, 0.4), "band": Color(0.08, 0.06, 0.04)}}
	s.merge(extra, true)
	return s


static func walk(scale: float, tier: int, anim: String, palette: Dictionary, extra := {}) -> Dictionary:
	var s := {"kind": "ant", "attack_anim": anim, "scale": scale, "tier": tier, "palette": palette, "wings": "folded",
		"gaster_style": "stinger", "head": Vector3(0.13, 0.11, 0.12), "head_shape": "round", "mandible": 0.9,
		"gaster": Vector3(0.18, 0.15, 0.3), "thorax_len": 0.8}
	s.merge(extra, true)
	return s


static func rows() -> Dictionary:
	return {
		"wasp_worker": walk(0.9, 1, "worker_nip", PAPER),
		"wasp_paper_guard": walk(1.3, 2, "soldier_bite", PAPER, {"head": Vector3(0.2, 0.15, 0.2), "head_shape": "square",
			"mandible": 1.5, "jaws": "crusher", "tank": true, "spikes": 2, "leg_thick": 1.25}),
		"wasp_sting_lancer": walk(1.05, 1, "spitter_acid", AMBER, {"gaster": Vector3(0.2, 0.17, 0.36), "role_sac": "acid",
			"glow": Color(1.0, 0.75, 0.2)}),
		"wasp_mud_dauber": walk(1.5, 2, "spitter_acid", DARK, {"gaster": Vector3(0.3, 0.26, 0.42), "gaster_style": "sac",
			"thorax_len": 1.2, "role_sac": "mud"}),
		"wasp_potter": walk(1.05, 2, "nurse_fluid_spit", AMBER, {"gaster": Vector3(0.24, 0.2, 0.32), "gaster_style": "sac",
			"role_sac": "acid", "glow": Color(0.8, 1.0, 0.3)}),
		"wasp_comb_nurse": walk(0.95, 1, "nurse_fluid_spit", PAPER, {"gaster": Vector3(0.22, 0.19, 0.3), "role_sac": "heal"}),
		"wasp_spider_hunter": walk(1.4, 3, "soldier_bite", DARK, {"head": Vector3(0.15, 0.12, 0.15), "mandible": 1.2,
			"leg_thick": 1.1, "gaster": Vector3(0.2, 0.17, 0.4), "glow": Color(1.0, 0.45, 0.1), "spikes": 1}),
		"wasp_yellowjacket": fly(1.0, 1, "bee_sting", Color(0.85, 0.6, 0.1), Color(0.95, 0.75, 0.1)),
		"wasp_martyr": fly(1.0, 2, "bee_fighter_dive_sting", Color(0.5, 0.2, 0.06), Color(0.95, 0.45, 0.1),
			{"abdomen": Vector3(0.09, 0.085, 0.32), "glow": Color(1.0, 0.5, 0.1), "eye_glow": Color(1.0, 0.4, 0.1)}),
		"wasp_nectar_tender": fly(1.25, 2, "jelly_sac_squeeze", Color(0.82, 0.62, 0.22), Color(0.95, 0.8, 0.4),
			{"abdomen": Vector3(0.09, 0.08, 0.3), "glow": Color(0.7, 1.0, 0.5), "sting": 0.05}),
		"wasp_hornet": fly(1.45, 3, "bee_fighter_dive_sting", Color(0.45, 0.2, 0.06), Color(0.9, 0.6, 0.12),
			{"head": Vector3(0.08, 0.075, 0.07), "eye_glow": Color(1.0, 0.6, 0.1), "sting": 0.24, "antenna": 0.7}),
		"wasp_giant_hornet": fly(2.2, 3, "bee_fighter_dive_sting", Color(0.4, 0.16, 0.05), Color(0.88, 0.55, 0.1),
			{"head": Vector3(0.09, 0.085, 0.08), "eye_glow": Color(1.0, 0.3, 0.1), "sting": 0.26, "horns": true}),
		"wasp_super_empress": fly(2.6, 3, "queen_apex_slam", Color(0.6, 0.58, 0.54), Color(0.92, 0.62, 0.12),
			{"head": Vector3(0.09, 0.085, 0.08), "eye_glow": Color(1.0, 0.85, 0.4), "sting": 0.3, "horns": true,
				"wing_tint": Color(0.75, 0.72, 0.66), "wing_alpha": 0.8}),
		"hero_hornet_warlord": fly(1.7, 3, "bee_fighter_dive_sting", Color(0.3, 0.12, 0.04), Color(0.9, 0.55, 0.1),
			{"eye_glow": Color(1.0, 0.25, 0.1), "sting": 0.25, "horns": true}),
		"hero_hornet_warlord_hybrid": fly(1.9, 3, "bee_fighter_dive_sting", Color(0.3, 0.1, 0.04), Color(0.92, 0.5, 0.1),
			{"eye_glow": Color(1.0, 0.2, 0.1), "sting": 0.28, "horns": true, "wing_w": 0.36}),
		"hero_hornet_warlord_apex": fly(2.2, 3, "bee_fighter_dive_sting", Color(0.15, 0.06, 0.03), Color(0.95, 0.45, 0.08),
			{"eye_glow": Color(1.0, 0.1, 0.05), "sting": 0.3, "horns": true, "wing_w": 0.4, "veins": true}),
		"hero_wasp_queen": walk(1.9, 3, "queen_royal_strike", AMBER, {"crown": true, "gaster": Vector3(0.34, 0.28, 0.6),
			"stance": 0.32}),
		"hero_wasp_queen_hybrid": walk(2.1, 3, "queen_hybrid_slash", AMBER, {"crown": true, "gaster": Vector3(0.4, 0.33, 0.7),
			"spikes": 1, "stance": 0.34, "glow": Color(1.0, 0.8, 0.3)}),
		"hero_wasp_queen_apex": walk(2.4, 3, "queen_apex_slam", PAPER, {"crown": true, "gaster": Vector3(0.45, 0.36, 0.8),
			"spikes": 2, "head_horns": true, "stance": 0.36, "glow": Color(1.0, 0.85, 0.4)}),
		"wasp_larva": {"kind": "larva", "attack_anim": "leech_latch", "scale": 1.0, "tier": 1, "length": 0.7,
			"girth": Vector2(0.14, 0.13), "curl": 0.6, "symbiont": "", "colors": {"body": Color(0.93, 0.9, 0.8),
			"head": Color(0.55, 0.36, 0.1)}, "glow": Color(1.0, 0.8, 0.3)},
	}


## Prop ids -> [builder, kind, size] (termite_props.gd cocoons and pools).
const STATICS := {
	"wasp_pupa_hornet": ["cocoon", "paper", 1.0], "wasp_pupa_spider_hunter": ["cocoon", "clay", 1.1],
	"wasp_mud_patch": ["pool", "mud", 1.0], "wasp_paper_snare": ["pool", "paper", 1.0],
	"wasp_venom_pot": ["pool", "venom", 0.8],
}
