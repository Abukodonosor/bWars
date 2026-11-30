## Termite model table (docs/TERMITES.md, docs/ART_DIRECTION.md): every
## termite unit and hero id as one compact spec row on a shared anatomy, so
## the race needs no per-id script. Pale ivory chitin with rust heads and
## mud tones; soldiers get huge plated heads; larvae are soft segmented
## worms with dark heads (larva_anatomy); flyers use winged_anatomy; the
## Mound Beetle uses beetle_anatomy. Pupae and pools are props
## (termite_props.gd). Buildings are procedural rows (procedural_specs.gd).
## Hooked into model_registry.gd next to the Extra list.
extends RefCounted

const ANATOMY := {
	"ant": "res://scripts/models/ant_anatomy.gd", "larva": "res://scripts/models/larva_anatomy.gd",
	"lacewing": "res://scripts/models/winged_anatomy.gd", "beetle": "res://scripts/models/beetle_anatomy.gd",
}
const Props := preload("res://scripts/models/termite_props.gd")

const IVORY := {"body": Color(0.86, 0.8, 0.66), "head": Color(0.62, 0.32, 0.13), "gaster": Color(0.8, 0.72, 0.58),
	"leg": Color(0.72, 0.62, 0.47)}
const ROYAL := {"body": Color(0.8, 0.66, 0.5), "head": Color(0.5, 0.22, 0.1), "gaster": Color(0.93, 0.86, 0.74),
	"leg": Color(0.6, 0.46, 0.32)}
const MUD := {"body": Color(0.5, 0.36, 0.24), "head": Color(0.36, 0.2, 0.1), "gaster": Color(0.56, 0.42, 0.28),
	"leg": Color(0.42, 0.3, 0.2)}
const BLOOD := {"body": Color(0.6, 0.11, 0.09), "head": Color(0.1, 0.04, 0.03), "leg": Color(0.35, 0.08, 0.06)}

## id -> spec (the anatomy's SPEC keys plus kind, key, attack_anim, scale).
const UNITS := {
	"termite_worker": {"kind": "ant", "attack_anim": "worker_nip", "scale": 0.95, "tier": 1, "palette": IVORY,
		"head": Vector3(0.13, 0.1, 0.12), "head_shape": "round", "gaster": Vector3(0.19, 0.15, 0.27), "mandible": 0.8},
	"termite_soldier": {"kind": "ant", "attack_anim": "soldier_bite", "scale": 1.3, "tier": 2, "palette": IVORY,
		"head": Vector3(0.27, 0.19, 0.31), "head_shape": "square", "mandible": 1.8, "jaws": "sickle", "tank": true,
		"gaster": Vector3(0.18, 0.15, 0.24), "leg_thick": 1.2},
	"termite_mud_mason": {"kind": "ant", "attack_anim": "nurse_fluid_spit", "scale": 1.15, "tier": 1, "palette": MUD,
		"head": Vector3(0.15, 0.11, 0.14), "gaster": Vector3(0.26, 0.22, 0.32), "gaster_style": "sac"},
	"termite_nasute": {"kind": "ant", "attack_anim": "spitter_acid", "scale": 1.05, "tier": 1, "palette": IVORY,
		"head": Vector3(0.15, 0.13, 0.22), "head_shape": "round", "mandible": 0.4, "role_sac": "acid",
		"glow": Color(0.7, 1.0, 0.3)},
	"termite_bombardier": {"kind": "ant", "attack_anim": "spitter_acid", "scale": 1.05, "tier": 2, "palette": ROYAL,
		"gaster": Vector3(0.3, 0.27, 0.36), "gaster_style": "physogastric", "role_sac": "acid", "glow": Color(1.0, 0.7, 0.2)},
	"termite_acid_sprayer": {"kind": "ant", "attack_anim": "spitter_acid", "scale": 1.55, "tier": 2, "palette": MUD,
		"head": Vector3(0.17, 0.14, 0.2), "gaster": Vector3(0.36, 0.3, 0.45), "gaster_style": "sac", "thorax": 1.2,
		"glow": Color(0.6, 1.0, 0.25)},
	"termite_nurse": {"kind": "ant", "attack_anim": "nurse_fluid_spit", "scale": 0.95, "tier": 1, "palette": ROYAL,
		"head": Vector3(0.12, 0.1, 0.12), "head_shape": "round", "gaster": Vector3(0.22, 0.19, 0.3)},
	"termite_queens_guard": {"kind": "ant", "attack_anim": "major_crush", "scale": 2.3, "tier": 3, "palette": ROYAL,
		"head": Vector3(0.3, 0.22, 0.32), "head_shape": "square", "mandible": 1.9, "jaws": "crusher", "tank": true,
		"spikes": 2, "spike_len": 0.1, "thorax": 1.3, "leg_thick": 1.4},
	"termite_super_king": {"kind": "ant", "attack_anim": "queen_apex_slam", "scale": 2.6, "tier": 3, "palette": ROYAL,
		"head": Vector3(0.26, 0.2, 0.28), "head_shape": "square", "mandible": 1.6, "jaws": "crusher", "crown": true,
		"tank": true, "spikes": 3, "thorax": 1.35, "leg_thick": 1.5, "gaster": Vector3(0.3, 0.25, 0.4)},
	"hero_termite_queen": {"kind": "ant", "attack_anim": "queen_royal_strike", "scale": 2.0, "tier": 3, "palette": ROYAL,
		"crown": true, "gaster": Vector3(0.42, 0.34, 0.75), "gaster_style": "physogastric", "egg_sac": true,
		"head": Vector3(0.17, 0.13, 0.16), "stance": 0.32},
	"hero_termite_queen_hybrid": {"kind": "ant", "attack_anim": "queen_hybrid_slash", "scale": 2.2, "tier": 3,
		"palette": ROYAL, "crown": true, "wings": "stubs", "gaster": Vector3(0.5, 0.4, 0.9), "gaster_style": "physogastric",
		"egg_sac": true, "spikes": 1, "stance": 0.34},
	"hero_termite_queen_apex": {"kind": "ant", "attack_anim": "queen_apex_slam", "scale": 2.5, "tier": 3, "palette": ROYAL,
		"crown": true, "wings": "folded", "gaster": Vector3(0.55, 0.44, 1.0), "gaster_style": "physogastric",
		"egg_sac": true, "spikes": 2, "head_horns": true, "stance": 0.36},
	"hero_mound_architect": {"kind": "ant", "attack_anim": "major_crush", "scale": 1.8, "tier": 3, "palette": MUD,
		"head": Vector3(0.22, 0.16, 0.24), "head_shape": "square", "mandible": 1.4, "jaws": "crusher", "role_sac": "mud",
		"gaster": Vector3(0.26, 0.22, 0.32), "gaster_style": "sac"},
	"hero_mound_architect_hybrid": {"kind": "ant", "attack_anim": "major_crush", "scale": 2.0, "tier": 3, "palette": MUD,
		"head": Vector3(0.26, 0.19, 0.28), "head_shape": "square", "mandible": 1.5, "jaws": "crusher", "tank": true,
		"role_sac": "mud", "spikes": 2, "leg_thick": 1.3},
	"hero_mound_architect_apex": {"kind": "ant", "attack_anim": "queen_apex_slam", "scale": 2.35, "tier": 3,
		"palette": MUD, "head": Vector3(0.28, 0.2, 0.3), "head_shape": "square", "mandible": 1.7, "jaws": "crusher",
		"tank": true, "crown": true, "spikes": 3, "thorax": 1.3, "leg_thick": 1.4},
	"termite_bloodworm": {"kind": "larva", "attack_anim": "leech_latch", "scale": 1.0, "tier": 1, "length": 0.78,
		"girth": Vector2(0.11, 0.1), "curl": 0.4, "symbiont": "", "colors": BLOOD, "glow": Color(1.0, 0.2, 0.15)},
	"termite_spine_caterpillar": {"kind": "larva", "attack_anim": "broodling_nibble", "scale": 1.1, "tier": 1,
		"length": 0.72, "girth": Vector2(0.16, 0.15), "curl": 0.3, "symbiont": "", "tendrils": true,
		"colors": {"body": Color(0.76, 0.78, 0.52), "head": Color(0.16, 0.1, 0.05)}, "glow": Color(0.9, 1.0, 0.3)},
	"termite_maggot": {"kind": "larva", "attack_anim": "leech_latch", "scale": 1.2, "tier": 2, "length": 0.78,
		"girth": Vector2(0.23, 0.21), "curl": 0.8, "symbiont": "", "colors": {"body": Color(0.92, 0.86, 0.74),
		"head": Color(0.12, 0.06, 0.04)}, "glow": Color(1.0, 0.3, 0.2)},
	"termite_earthworm": {"kind": "larva", "attack_anim": "leech_latch", "scale": 1.15, "tier": 1, "length": 1.05,
		"girth": Vector2(0.11, 0.1), "curl": 0.1, "symbiont": "", "colors": {"body": Color(0.62, 0.36, 0.32),
		"head": Color(0.3, 0.12, 0.1), "leg": Color(0.5, 0.3, 0.26)}},
	"hero_bloodworm_matriarch": {"kind": "larva", "attack_anim": "leech_latch", "scale": 1.8, "tier": 3, "length": 1.1,
		"girth": Vector2(0.24, 0.22), "curl": 0.5, "symbiont": "bulb", "tendrils": true, "colors": BLOOD,
		"glow": Color(1.0, 0.15, 0.1)},
	"hero_bloodworm_matriarch_hybrid": {"kind": "larva", "attack_anim": "leech_latch", "scale": 2.0, "tier": 3,
		"length": 1.2, "girth": Vector2(0.27, 0.24), "curl": 0.6, "symbiont": "bulb", "tendrils": true, "colors": BLOOD,
		"glow": Color(1.0, 0.1, 0.25)},
	"hero_bloodworm_matriarch_apex": {"kind": "larva", "attack_anim": "leech_latch", "scale": 2.4, "tier": 3,
		"length": 1.3, "girth": Vector2(0.3, 0.27), "curl": 0.7, "symbiont": "bulb", "tendrils": true,
		"colors": {"body": Color(0.45, 0.04, 0.06), "head": Color(0.08, 0.02, 0.02)}, "glow": Color(1.0, 0.05, 0.1)},
	"termite_alate": {"kind": "lacewing", "attack_anim": "bee_sting", "scale": 1.0, "tier": 2, "air": true,
		"thorax": Vector3(0.06, 0.055, 0.09), "abdomen": Vector3(0.055, 0.05, 0.26), "abd_segs": 6,
		"head": Vector3(0.055, 0.05, 0.05), "eye": 0.6, "wing": 0.66, "wing_w": 0.3, "hind": 1.0, "roof": 0.2,
		"antenna": 0.4, "wing_alpha": 0.4, "wing_tint": Color(0.95, 0.9, 0.78),
		"colors": {"body": Color(0.45, 0.3, 0.18), "abdomen": Color(0.55, 0.38, 0.22), "leg": Color(0.7, 0.6, 0.45)}},
	"termite_parasitoid_wasp": {"kind": "lacewing", "attack_anim": "bee_fighter_dive_sting", "scale": 1.3, "tier": 3,
		"air": true, "thorax": Vector3(0.07, 0.065, 0.1), "abdomen": Vector3(0.05, 0.05, 0.36), "abd_segs": 6,
		"head": Vector3(0.065, 0.06, 0.06), "eye": 0.8, "wing": 0.5, "wing_w": 0.32, "hind": 0.7, "sting": 0.22,
		"antenna": 0.7, "eye_glow": Color(1.0, 0.2, 0.1), "wing_tint": Color(0.5, 0.2, 0.15), "plates": true,
		"colors": {"body": Color(0.14, 0.06, 0.05), "abdomen": Color(0.5, 0.08, 0.06), "leg": Color(0.6, 0.3, 0.1),
			"band": Color(0.9, 0.75, 0.55)}},
	"termite_dust_moth": {"kind": "lacewing", "attack_anim": "jelly_sac_squeeze", "scale": 1.35, "tier": 3, "air": true,
		"thorax": Vector3(0.08, 0.075, 0.1), "abdomen": Vector3(0.065, 0.06, 0.28), "abd_segs": 6,
		"head": Vector3(0.06, 0.055, 0.05), "eye": 0.7, "wing": 0.62, "wing_w": 0.85, "hind": 0.75, "roof": 0.4,
		"antenna": 0.6, "wing_alpha": 0.9, "wing_tint": Color(0.95, 0.9, 0.74), "eye_glow": Color(0.7, 0.95, 1.0),
		"glow": Color(0.8, 1.0, 0.9), "colors": {"body": Color(0.82, 0.78, 0.66), "abdomen": Color(0.86, 0.82, 0.7),
			"leg": Color(0.7, 0.64, 0.52), "band": Color(0.6, 0.5, 0.38)}},
	"termite_mound_beetle": {"kind": "beetle", "attack_anim": "beetle_horn_toss", "scale": 1.7, "tier": 3, "horn": 0.6,
		"shell": Color(0.32, 0.22, 0.14)},
}
## Prop ids -> [builder, kind, size].
const STATICS := {
	"termite_pupa_wasp": ["cocoon", "wasp", 1.0], "termite_chrysalis": ["cocoon", "moth", 1.0],
	"termite_pupa_beetle": ["cocoon", "beetle", 1.3], "termite_mud_pool": ["pool", "mud", 1.0],
	"termite_resin_pool": ["pool", "resin", 1.0],
}


static func has_model(id: String) -> bool:
	return UNITS.has(id) or STATICS.has(id)


static func is_static(id: String) -> bool:
	return STATICS.has(id)


static func build_static(id: String, team: Color) -> Node3D:
	var row: Array = STATICS[id]
	if row[0] == "cocoon":
		return Props.cocoon(row[1], team, float(row[2]))
	return Props.pool(row[1], team, float(row[2]))


## Spec with its key filled in ({} when unknown).
static func spec(id: String) -> Dictionary:
	if not UNITS.has(id):
		return {}
	var s: Dictionary = (UNITS[id] as Dictionary).duplicate()
	s.key = id
	return s


static func build_unit(_id: String, s: Dictionary, team: Color) -> Node3D:
	return (load(ANATOMY[s.kind]) as GDScript).call("build", s, team)


static func all_ids() -> PackedStringArray:
	var out := PackedStringArray(UNITS.keys())
	out.append_array(PackedStringArray(STATICS.keys()))
	return out
