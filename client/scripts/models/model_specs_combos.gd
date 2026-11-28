## Model rows for the combo kit units (docs/COMBOS.md): cheap variants on the
## winged anatomy and the termite pool prop, no new meshes. Read by
## model_registry_races.gd next to the wasp and shared rows.
extends RefCounted

const Wasps := preload("res://scripts/models/model_specs_wasps.gd")


static func rows() -> Dictionary:
	return {
		# A spiderling under a silk sail: pale, wide, nearly opaque "wings" read as the balloon.
		"spider_balloon_carrier": Wasps.fly(1.2, 2, "jelly_sac_squeeze", Color(0.18, 0.13, 0.1), Color(0.3, 0.22, 0.16),
			{"wing_tint": Color(0.95, 0.95, 0.92), "wing_alpha": 0.75, "wing": 0.7, "wing_w": 0.45, "sting": 0.0,
				"abdomen": Vector3(0.1, 0.09, 0.16), "abd_segs": 2, "antenna": 0.2}),
		# A flat, long centipede gliding on skin flaps, glowing leg tips (luminous species).
		"centipede_glider": Wasps.fly(1.35, 2, "bee_sting", Color(0.55, 0.2, 0.08), Color(0.7, 0.3, 0.1),
			{"abdomen": Vector3(0.06, 0.035, 0.55), "abd_segs": 10, "wing_tint": Color(0.75, 0.35, 0.15), "wing_alpha": 0.6,
				"wing_w": 0.4, "sting": 0.0, "glow": Color(0.5, 1.0, 0.6), "antenna": 0.9}),
	}


## Prop ids -> [builder, kind, size] (termite_props.gd pools).
const STATICS := {
	"spider_web_sheet": ["pool", "paper", 1.0],
}
