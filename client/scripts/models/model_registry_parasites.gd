## Parasite brood model table (docs/PARASITES.md, docs/ART_DIRECTION.md):
## every parasite unit and hero id as one spec row, no per-id scripts.
## Palette: dried-blood red, bile yellow-green, pale grey-pink, dark chitin,
## alien metal finish. Ticks are round engorged arachnids with small armoured
## heads and eight legs (spider_anatomy); fleas, lice and bed bugs are
## parasite_anatomy hexapods; the leech is parasite_leech; the mosquito is
## winged_anatomy with a proboscis deco. The nymph molt and the pools are
## props (parasite_props.gd); buildings are procedural rows. Hooked into
## model_registry.gd next to the termite table.
extends RefCounted

const ANATOMY := {
	"tick": "res://scripts/models/spider_anatomy.gd", "parasite": "res://scripts/models/parasite_anatomy.gd",
	"leech": "res://scripts/models/parasite_leech.gd", "mosquito": "res://scripts/models/winged_anatomy.gd",
}
const Props := preload("res://scripts/models/parasite_props.gd")

const CHITIN := Color(0.14, 0.09, 0.08)
const BILE := Color(0.78, 0.95, 0.22)
const RED := Color(1.0, 0.14, 0.1)
## Tick palettes (spider_anatomy keys).
const TICK := {"body": Color(0.3, 0.13, 0.1), "abdomen": Color(0.58, 0.12, 0.1), "leg": Color(0.16, 0.08, 0.07),
	"band": Color(0.78, 0.62, 0.6), "fang": Color(0.82, 0.74, 0.62), "seam": RED, "glow": RED}
const GREY_TICK := {"body": CHITIN, "abdomen": Color(0.66, 0.56, 0.56), "leg": Color(0.14, 0.09, 0.08),
	"band": Color(0.5, 0.08, 0.08), "fang": Color(0.82, 0.74, 0.62), "seam": RED, "glow": RED}
const BILE_TICK := {"body": Color(0.22, 0.16, 0.08), "abdomen": Color(0.6, 0.62, 0.2), "leg": Color(0.16, 0.1, 0.06),
	"band": Color(0.36, 0.06, 0.05), "fang": Color(0.82, 0.74, 0.62), "seam": BILE, "glow": BILE}
const ROYAL_TICK := {"body": Color(0.1, 0.05, 0.05), "abdomen": Color(0.45, 0.04, 0.07), "leg": Color(0.12, 0.06, 0.05),
	"band": Color(0.9, 0.7, 0.4), "fang": Color(0.9, 0.78, 0.5), "seam": Color(1.0, 0.3, 0.2), "glow": RED}
## Hexapod palettes (parasite_anatomy keys).
const PALE := {"body": Color(0.84, 0.74, 0.72), "head": Color(0.52, 0.42, 0.4), "leg": Color(0.66, 0.56, 0.54), "glow": RED}
const GREY := {"body": Color(0.62, 0.5, 0.5), "head": Color(0.3, 0.2, 0.2), "leg": Color(0.45, 0.34, 0.32), "glow": RED}
const FLEA := {"body": Color(0.36, 0.15, 0.1), "head": Color(0.2, 0.08, 0.06), "leg": Color(0.28, 0.12, 0.08), "glow": RED}
const DOCTOR := {"body": Color(0.18, 0.16, 0.1), "head": Color(0.1, 0.09, 0.06), "leg": Color(0.22, 0.2, 0.12), "glow": BILE}
const PRINCE := {"body": Color(0.28, 0.08, 0.1), "head": Color(0.12, 0.04, 0.05), "leg": Color(0.3, 0.12, 0.1),
	"glow": Color(1.0, 0.78, 0.3)}
const RUST := {"body": Color(0.56, 0.2, 0.09), "head": Color(0.3, 0.1, 0.05), "leg": Color(0.42, 0.18, 0.09), "glow": RED}


static func tick(scale: float, tier: int, anim: String, pal: Dictionary, abd: Vector3, extra := {}) -> Dictionary:
	var s := {"kind": "tick", "attack_anim": anim, "scale": scale, "tier": tier, "palette": pal, "abd": abd,
		"abd_shape": "round", "pro": Vector3(0.6, 0.65, 0.55), "legs": [0.55, 0.5, 0.5, 0.55], "hair": 0.0,
		"pattern": "none", "eyes": "tiny", "fang": 0.7, "spinnerets": 0.3, "stance": 0.16, "eye_glow": 0.7}
	s.merge(extra, true)
	return s


static func bug(scale: float, tier: int, anim: String, pal: Dictionary, body: Vector3, head: Vector3, extra := {}) -> Dictionary:
	var s := {"kind": "parasite", "attack_anim": anim, "scale": scale, "tier": tier, "palette": pal, "body": body,
		"head": head}
	s.merge(extra, true)
	return s


static func flea(scale: float, tier: int, anim: String, pal: Dictionary, extra := {}) -> Dictionary:
	var s := bug(scale, tier, anim, pal, Vector3(0.075, 0.15, 0.2), Vector3(0.045, 0.06, 0.05),
		{"legs": [0.9, 1.1, 2.3], "hind_thick": 1.8, "leg_len": 0.17, "beak": 0.06, "segs": 7, "spikes": 1})
	s.merge(extra, true)
	return s


static func rows() -> Dictionary:
	return {
		"parasite_louse": bug(0.9, 1, "worker_nip", PALE, Vector3(0.13, 0.05, 0.2), Vector3(0.05, 0.04, 0.05),
			{"legs": [0.9, 0.9, 0.95], "claw": 0.05, "translucent": 0.7, "blood": 0.4}),
		"parasite_biting_louse": bug(0.85, 1, "soldier_bite", GREY, Vector3(0.15, 0.055, 0.22), Vector3(0.06, 0.045, 0.05),
			{"legs": [1.0, 0.95, 1.0], "claw": 0.08, "translucent": 0.55, "blood": 1.0, "spikes": 1}),
		"parasite_transfuser": bug(1.0, 1, "nurse_fluid_spit", PALE, Vector3(0.16, 0.07, 0.23), Vector3(0.05, 0.045, 0.05),
			{"legs": [0.9, 0.9, 0.9], "claw": 0.04, "translucent": 0.75, "blood": 1.2, "role_sac": "heal", "beak": 0.1}),
		"parasite_bed_bug": bug(1.3, 3, "soldier_bite", RUST, Vector3(0.2, 0.045, 0.21), Vector3(0.06, 0.035, 0.05),
			{"legs": [0.85, 0.85, 0.9], "beak": 0.14, "blood": 0.7, "spikes": 2, "segs": 8, "stance": 0.12}),
		"parasite_dart_flea": flea(1.0, 1, "spitter_acid", FLEA, {"attack": "ranged"}),
		"parasite_plague_doctor": flea(1.1, 2, "jelly_sac_squeeze", DOCTOR, {"body": Vector3(0.085, 0.16, 0.22),
			"mask": true, "beak": 0.22, "role_sac": "heal", "legs": [0.9, 1.1, 2.0]}),
		"hero_flea_prince": flea(1.8, 3, "queen_royal_strike", PRINCE, {"crown": true, "legs": [1.0, 1.2, 2.5],
			"hind_thick": 2.0, "spikes": 2}),
		"hero_flea_prince_hybrid": flea(2.0, 3, "queen_hybrid_slash", PRINCE, {"crown": true, "legs": [1.0, 1.25, 2.6],
			"hind_thick": 2.1, "spikes": 3, "blood": 0.8}),
		"hero_flea_prince_apex": flea(2.3, 3, "queen_apex_slam", PRINCE, {"crown": true, "legs": [1.1, 1.3, 2.8],
			"hind_thick": 2.3, "spikes": 4, "blood": 1.2, "role_sac": "fire", "body": Vector3(0.09, 0.17, 0.23)}),
		"parasite_seed_tick": tick(0.8, 1, "leech_latch", TICK, Vector3(0.2, 0.12, 0.22), {"abd_shape": "flat"}),
		"parasite_armoured_tick": tick(1.5, 2, "major_crush", GREY_TICK, Vector3(0.3, 0.16, 0.32), {"abd_shape": "flat",
			"tank": true, "pattern": "bands", "leg_thick": 1.4, "legs": [0.6, 0.55, 0.55, 0.6]}),
		"parasite_burst_tick": tick(1.0, 2, "leech_latch", TICK, Vector3(0.3, 0.3, 0.32), {"role_sac": "fire"}),
		"parasite_bloated_tick": tick(1.6, 2, "spitter_acid", BILE_TICK, Vector3(0.38, 0.34, 0.42), {"role_sac": "acid",
			"attack": "ranged", "humps": true}),
		"parasite_behemoth_tick": tick(2.7, 3, "major_crush", ROYAL_TICK, Vector3(0.45, 0.4, 0.5), {"tank": true,
			"humps": true, "pattern": "runes", "leg_thick": 1.6, "legs": [0.65, 0.6, 0.6, 0.65]}),
		"hero_tick_matriarch": tick(2.1, 3, "queen_royal_strike", ROYAL_TICK, Vector3(0.4, 0.34, 0.46), {"crown": true,
			"pattern": "folium", "raise_front": 0.3}),
		"hero_tick_matriarch_hybrid": tick(2.3, 3, "queen_hybrid_slash", ROYAL_TICK, Vector3(0.44, 0.38, 0.5),
			{"crown": true, "pattern": "folium", "humps": true, "raise_front": 0.35, "leg_thick": 1.3}),
		"hero_tick_matriarch_apex": tick(2.6, 3, "queen_apex_slam", ROYAL_TICK, Vector3(0.5, 0.42, 0.56), {"crown": true,
			"pattern": "runes", "humps": true, "tank": true, "raise_front": 0.4, "leg_thick": 1.5}),
		"parasite_bile_leech": {"kind": "leech", "attack_anim": "nurse_fluid_spit", "scale": 1.05, "tier": 2, "length": 1.0,
			"width": 1.0, "glands": 5, "attack": "ranged", "palette": {"body": Color(0.34, 0.36, 0.12),
				"dark": Color(0.2, 0.04, 0.04), "glow": BILE}},
		"parasite_giant_mosquito": {"kind": "mosquito", "attack_anim": "bee_sting", "scale": 1.6, "tier": 2, "air": true,
			"thorax": Vector3(0.07, 0.07, 0.1), "abdomen": Vector3(0.05, 0.05, 0.42), "abd_segs": 7,
			"head": Vector3(0.05, 0.05, 0.05), "eye": 0.7, "leg_len": 0.42, "wing": 0.6, "wing_w": 0.22, "hind": 0.0,
			"antenna": 0.5, "proboscis": 0.45, "wing_tint": Color(0.8, 0.7, 0.66), "wing_alpha": 0.35, "plates": true,
			"eye_glow": RED, "glow": RED, "band_freq": 14.0, "colors": {"body": CHITIN, "abdomen": Color(0.5, 0.08, 0.07),
				"leg": Color(0.7, 0.62, 0.6), "band": Color(0.8, 0.72, 0.7), "dark": Color(0.06, 0.03, 0.03)}},
		"parasite_super_blood_queen": {"kind": "mosquito", "attack_anim": "queen_apex_slam", "scale": 3.0, "tier": 3,
			"air": true, "thorax": Vector3(0.11, 0.1, 0.12), "abdomen": Vector3(0.2, 0.18, 0.5), "abd_segs": 5,
			"head": Vector3(0.06, 0.055, 0.055), "eye": 0.6, "leg_len": 0.3, "wing": 0.75, "wing_w": 0.32, "hind": 0.7,
			"antenna": 0.4, "proboscis": 0.5, "scutum": true, "horns": 3, "wing_tint": Color(0.55, 0.12, 0.12),
			"wing_alpha": 0.6, "veins": 1.0, "plates": true, "eye_glow": Color(1.0, 0.3, 0.15), "glow": RED,
			"colors": {"body": Color(0.1, 0.05, 0.05), "abdomen": Color(0.45, 0.04, 0.07), "leg": Color(0.14, 0.07, 0.06),
				"band": Color(0.9, 0.7, 0.4), "dark": Color(0.05, 0.02, 0.02)}},
	}


## Prop ids -> [builder, kind, size].
const STATICS := {
	"parasite_tick_nymph": ["nymph", "", 1.0], "parasite_blood_puddle": ["pool", "blood", 1.0],
	"parasite_bile_slick": ["pool", "bile", 1.0],
}

static var _rows: Dictionary = {}


static func _all() -> Dictionary:
	if _rows.is_empty():
		_rows = rows()
	return _rows


static func has_model(id: String) -> bool:
	return _all().has(id) or STATICS.has(id)


static func is_static(id: String) -> bool:
	return STATICS.has(id)


static func build_static(id: String, team: Color) -> Node3D:
	var row: Array = STATICS[id]
	if row[0] == "nymph":
		return Props.nymph(team, float(row[2]))
	return Props.pool(row[1], team, float(row[2]))


## Spec with its key filled in ({} when unknown).
static func spec(id: String) -> Dictionary:
	if not _all().has(id):
		return {}
	var s: Dictionary = (_all()[id] as Dictionary).duplicate()
	s.key = id
	return s


static func build_unit(_id: String, s: Dictionary, team: Color) -> Node3D:
	var script := load(ANATOMY[s.kind]) as GDScript
	if s.kind == "mosquito":
		return script.call("build", s, team, Callable(Props, "mosquito_deco"))
	return script.call("build", s, team)


static func all_ids() -> PackedStringArray:
	var out := PackedStringArray(_all().keys())
	out.append_array(PackedStringArray(STATICS.keys()))
	return out
