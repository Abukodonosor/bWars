## Model rows for the ant and spider roster additions and the parked bees:
## each id starts from the closest unit script ("base") and changes size,
## colours and parts, so no two read alike. Read by model_registry_races.gd.
## The Catapult Beetle uses beetle_anatomy's launch arm (catapult) and its
## own lob (attack_anims catapult_lob); the other siege units keep the
## siege rig of their base (bombardier, slinger).
extends RefCounted


static func _c(r: float, g: float, b: float) -> Color:
	return Color(r, g, b)


## Ant palette (ant_anatomy: body, head, gaster, leg, seam, glow).
static func _ant(body: Color, head: Color, gaster: Color, glow: Color) -> Dictionary:
	return {"body": body, "head": head, "gaster": gaster, "leg": body.darkened(0.6), "seam": glow, "glow": glow}


## Spider palette (spider_anatomy: body, abdomen, leg, band, fang, seam, glow).
static func _spi(body: Color, abd: Color, band: Color, glow: Color) -> Dictionary:
	return {"body": body, "abdomen": abd, "leg": body.darkened(0.4), "band": band, "fang": _c(0.85, 0.8, 0.7),
		"seam": glow, "glow": glow}


## A bee or wasp on the winged anatomy (lacewing base), yellow-black bands.
static func _bee(scale: float, anim: String, body: Color, band: Color, extra := {}) -> Dictionary:
	var s := {"base": "centipede_lacewing", "attack_anim": anim, "scale": scale, "air": true, "sting": 0.5,
		"thorax": Vector3(0.09, 0.08, 0.1), "abdomen": Vector3(0.09, 0.08, 0.17), "abd_segs": 5, "wing": 0.42,
		"wing_w": 0.2, "hind": 0.7, "band_freq": 12.0, "wing_tint": _c(0.9, 0.85, 0.6), "wing_alpha": 0.4,
		"colors": {"body": body, "abdomen": band, "leg": body.darkened(0.5), "band": _c(0.08, 0.06, 0.03)}}
	s.merge(extra, true)
	return s


static func rows() -> Dictionary:
	var bronze := _c(0.42, 0.26, 0.11)
	return {
		# Ants.
		"ant_catapult_beetle": {"base": "ant_bombardier_beetle", "attack_anim": "catapult_lob", "scale": 1.6, "tier": 2,
			"mortar": false, "catapult": true, "shell": bronze, "legs": 0.8, "elytra": Vector3(0.32, 0.24, 0.32)},
		"ant_super_beetle": {"base": "ant_rhino_beetle", "scale": 2.6, "tier": 3, "horn": 1.5, "shell": _c(0.08, 0.06, 0.1)},
		"ant_super_magma_beetle": {"base": "ant_rhino_beetle", "scale": 2.7, "tier": 3, "horn": 1.25, "shell": _c(0.3, 0.06, 0.02)},
		"ant_bullet_ant": {"base": "ant_soldier", "scale": 1.45, "tier": 2, "attack_anim": "bullet_sting", "spikes": 2,
			"palette": _ant(_c(0.36, 0.14, 0.06), _c(0.24, 0.08, 0.04), _c(0.5, 0.2, 0.08), _c(1.0, 0.4, 0.1))},
		"ant_burster": {"base": "ant_spitter", "scale": 1.0, "tier": 2, "gaster": Vector3(0.34, 0.32, 0.4),
			"palette": _ant(_c(0.5, 0.46, 0.2), _c(0.3, 0.26, 0.1), _c(0.85, 0.75, 0.2), _c(1.0, 0.9, 0.2))},
		"ant_herald": {"base": "ant_soldier", "scale": 1.25, "tier": 2, "crown": true, "antenna": 1.5,
			"palette": _ant(_c(0.6, 0.52, 0.3), _c(0.45, 0.36, 0.18), _c(0.7, 0.6, 0.32), _c(1.0, 0.85, 0.4))},
		"ant_resin_layer": {"base": "ant_spitter", "scale": 1.1, "tier": 2, "gaster_style": "sac",
			"palette": _ant(_c(0.55, 0.32, 0.08), _c(0.4, 0.22, 0.05), _c(0.9, 0.55, 0.1), _c(1.0, 0.7, 0.15))},
		"ant_thorn_archer": {"base": "ant_spitter", "scale": 1.05, "tier": 1, "spikes": 2, "spike_len": 0.12,
			"palette": _ant(_c(0.3, 0.38, 0.16), _c(0.2, 0.26, 0.1), _c(0.35, 0.45, 0.18), _c(0.7, 1.0, 0.3))},
		"ant_thorn_marksman": {"base": "ant_spitter", "scale": 1.15, "tier": 2, "spikes": 3, "spike_len": 0.16, "head_shape": "square",
			"palette": _ant(_c(0.24, 0.32, 0.12), _c(0.16, 0.2, 0.08), _c(0.28, 0.38, 0.14), _c(0.6, 1.0, 0.25))},
		"ant_thorn_volleyer": {"base": "ant_spitter", "scale": 1.2, "tier": 2, "spikes": 4, "spike_len": 0.1,
			"gaster": Vector3(0.3, 0.28, 0.38), "palette": _ant(_c(0.34, 0.3, 0.14), _c(0.22, 0.2, 0.08), _c(0.4, 0.36, 0.16),
			_c(0.85, 1.0, 0.3))},
		"ant_alate": {"base": "ant_soldier", "scale": 1.1, "tier": 2, "wings": true, "attack_anim": "spitter_acid",
			"palette": _ant(_c(0.4, 0.26, 0.2), _c(0.3, 0.18, 0.14), _c(0.5, 0.32, 0.24), _c(0.9, 0.6, 1.0))},
		# Spiders.
		"spider_wolf": {"base": "spider_trapdoor", "scale": 1.3, "hair": 1.6, "pattern": "bands", "eyes": "big",
			"palette": _spi(_c(0.32, 0.24, 0.16), _c(0.36, 0.28, 0.18), _c(0.6, 0.5, 0.35), _c(0.9, 0.7, 0.3))},
		"spider_needle_spinner": {"base": "spider_weaver", "scale": 1.1, "spinnerets": 1.2,
			"palette": _spi(_c(0.2, 0.22, 0.3), _c(0.3, 0.34, 0.45), _c(0.8, 0.85, 0.95), _c(0.5, 0.8, 1.0))},
		"spider_needle_storm": {"base": "spider_weaver", "scale": 1.35, "tier": 3, "spinnerets": 1.6, "humps": true,
			"palette": _spi(_c(0.14, 0.16, 0.26), _c(0.22, 0.26, 0.42), _c(0.9, 0.95, 1.0), _c(0.4, 0.7, 1.0))},
		"spider_orb_weaver": {"base": "spider_weaver", "scale": 1.3, "abd_shape": "round", "pattern": "spots",
			"palette": _spi(_c(0.45, 0.38, 0.12), _c(0.8, 0.7, 0.2), _c(0.15, 0.12, 0.05), _c(1.0, 0.9, 0.3))},
		"spider_snare_weaver": {"base": "spider_weaver", "scale": 1.2, "hair": 0.8,
			"palette": _spi(_c(0.3, 0.2, 0.32), _c(0.42, 0.3, 0.46), _c(0.9, 0.85, 0.95), _c(0.8, 0.5, 1.0))},
		"spider_spitting_sniper": {"base": "spider_widow", "scale": 1.35, "pattern": "spots", "abd_shape": "tall",
			"palette": _spi(_c(0.5, 0.42, 0.3), _c(0.62, 0.52, 0.36), _c(0.15, 0.1, 0.06), _c(1.0, 0.6, 0.2))},
		"spider_balloon_bomber": {"base": "spider_widow", "scale": 1.0, "abd": Vector3(0.38, 0.38, 0.38),
			"palette": _spi(_c(0.25, 0.3, 0.2), _c(0.6, 0.75, 0.3), _c(0.9, 0.95, 0.6), _c(0.8, 1.0, 0.3))},
		"spider_super_tarantula": {"base": "spider_giant_tarantula", "scale": 2.9, "hair": 3.5,
			"palette": _spi(_c(0.18, 0.1, 0.14), _c(0.3, 0.12, 0.2), _c(0.9, 0.4, 0.6), _c(1.0, 0.3, 0.6))},
		"spider_super_tide_widow": {"base": "spider_widow", "scale": 2.8, "tier": 3,
			"palette": _spi(_c(0.06, 0.12, 0.18), _c(0.1, 0.25, 0.35), _c(0.3, 0.9, 1.0), _c(0.3, 0.9, 1.0))},
		# Bees (parked race): wasp-waisted flyers, each its own size and bands.
		"bee_swarmling": _bee(0.7, "bee_sting", _c(0.3, 0.24, 0.08), _c(0.9, 0.75, 0.15)),
		"bee_guard": _bee(1.15, "bee_sting", _c(0.25, 0.2, 0.06), _c(0.85, 0.65, 0.1), {"horns": 1, "plates": true}),
		"bee_banner_drone": _bee(1.1, "bee_fighter_dive_sting", _c(0.32, 0.25, 0.1), _c(1.0, 0.85, 0.3), {"wing": 0.55}),
		"bee_honey_dripper": _bee(1.0, "spitter_acid", _c(0.36, 0.26, 0.08), _c(1.0, 0.7, 0.1), {"abdomen": Vector3(0.11, 0.1, 0.2)}),
		"bee_honey_bomber": _bee(1.5, "bombardier_mortar", _c(0.3, 0.2, 0.06), _c(0.95, 0.6, 0.05), {"abdomen": Vector3(0.15, 0.14, 0.26)}),
		"bee_hornet": _bee(1.3, "bee_fighter_dive_sting", _c(0.4, 0.16, 0.06), _c(0.95, 0.55, 0.1), {"jaws": 0.6}),
		"bee_pollen_drifter": _bee(0.95, "nurse_fluid_spit", _c(0.4, 0.34, 0.16), _c(1.0, 0.9, 0.4), {"wing_alpha": 0.25}),
		"bee_royal_nurse": _bee(0.9, "jelly_sac_squeeze", _c(0.45, 0.36, 0.2), _c(1.0, 0.95, 0.6)),
		"bee_sting_bomber": _bee(0.9, "bullet_sting", _c(0.2, 0.16, 0.06), _c(1.0, 0.4, 0.1), {"sting": 0.9}),
		"bee_stinger_archer": _bee(0.95, "weaver_web_shot", _c(0.26, 0.22, 0.1), _c(0.9, 0.8, 0.2), {"sting": 0.8}),
		"bee_wasp_raider": _bee(1.05, "runner_double_snap", _c(0.12, 0.1, 0.06), _c(1.0, 0.8, 0.0), {"jaws": 0.5}),
		"bee_bumblebee": _bee(2.0, "major_crush", _c(0.16, 0.12, 0.06), _c(0.95, 0.75, 0.2), {"thorax": Vector3(0.13, 0.12, 0.12),
			"abdomen": Vector3(0.14, 0.13, 0.18), "plates": true}),
		"bee_super_sky_hornet": _bee(3.0, "queen_apex_slam", _c(0.3, 0.1, 0.05), _c(1.0, 0.45, 0.05), {"horns": 3, "jaws": 0.9,
			"plates": true}),
	}
