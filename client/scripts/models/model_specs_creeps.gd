## Model rows for the neutral creeps (docs/NEUTRALS.md): every walking or
## flying creep on the closest unit script ("base") in wild, unarmoured
## colours (no team metal), each its own size and parts. Rooted plants and
## the mud and slime creatures are procedural rows (procedural_specs.gd).
## Read by model_registry_races.gd.
extends RefCounted


static func _c(r: float, g: float, b: float) -> Color:
	return Color(r, g, b)


static func _ant(base: String, scale: float, body: Color, extra := {}) -> Dictionary:
	var s := {"base": base, "scale": scale, "tier": 1, "palette": {"body": body, "head": body.darkened(0.3),
		"gaster": body.lightened(0.08), "leg": body.darkened(0.6), "seam": body.lightened(0.4), "glow": body.lightened(0.5)}}
	s.merge(extra, true)
	return s


static func _spi(base: String, scale: float, body: Color, abd: Color, extra := {}) -> Dictionary:
	var s := {"base": base, "scale": scale, "tier": 1, "palette": {"body": body, "abdomen": abd, "leg": body.darkened(0.4),
		"band": abd.lightened(0.3), "fang": Color(0.85, 0.8, 0.7), "seam": abd, "glow": abd.lightened(0.4)}}
	s.merge(extra, true)
	return s


static func _beetle(scale: float, shell: Color, horn: float, extra := {}) -> Dictionary:
	var s := {"base": "ant_rhino_beetle", "scale": scale, "tier": 1, "shell": shell, "horn": horn}
	s.merge(extra, true)
	return s


static func _fly(scale: float, body: Color, abd: Color, extra := {}) -> Dictionary:
	var s := {"base": "centipede_lacewing", "scale": scale, "tier": 1, "air": true,
		"colors": {"body": body, "abdomen": abd, "leg": body.darkened(0.5), "band": abd.darkened(0.5)}}
	s.merge(extra, true)
	return s


static func _grub(scale: float, body: Color, head: Color, extra := {}) -> Dictionary:
	var s := {"base": "centipede_grub", "scale": scale, "tier": 1, "colors": {"body": body, "head": head, "leg": head},
		"symbiont": ""}
	s.merge(extra, true)
	return s


static func _centi(base: String, scale: float, body: Color, extra := {}) -> Dictionary:
	var s := {"base": base, "scale": scale, "tier": 1, "colors": {"body": body, "head": body.darkened(0.3),
		"leg": body.lightened(0.2), "tail": body.darkened(0.2)}}
	s.merge(extra, true)
	return s


static func rows() -> Dictionary:
	return {
		# Ants and ant-likes.
		"creep_rogue_ant": _ant("ant_soldier", 1.1, _c(0.3, 0.2, 0.14)),
		"creep_cordyceps_ant": _ant("ant_soldier", 1.0, _c(0.36, 0.3, 0.22), {"head_horns": true, "spikes": 2}),
		"creep_termite_soldier": _ant("ant_major", 1.2, _c(0.7, 0.62, 0.46), {"head_shape": "square"}),
		"creep_earwig": _ant("ant_soldier", 1.1, _c(0.32, 0.14, 0.08), {"jaws": "blade", "mandible": 1.8}),
		"creep_aphid": _ant("ant_worker", 0.7, _c(0.45, 0.7, 0.25), {"gaster": Vector3(0.18, 0.17, 0.2)}),
		"creep_firefly": _ant("ant_spitter", 0.8, _c(0.2, 0.18, 0.1), {"glow": _c(0.9, 1.0, 0.3), "wings": true}),
		# Beetles.
		"creep_ground_beetle": _beetle(1.2, _c(0.08, 0.1, 0.14), 0.3),
		"creep_rove_beetle": _beetle(0.9, _c(0.16, 0.08, 0.04), 0.2, {"elytra": Vector3(0.2, 0.14, 0.18)}),
		"creep_ladybug": _beetle(0.9, _c(0.75, 0.08, 0.05), 0.1, {"elytra": Vector3(0.3, 0.24, 0.28)}),
		"creep_stag_beetle": _beetle(1.6, _c(0.18, 0.1, 0.05), 1.3),
		"creep_rhino_ancient": _beetle(2.4, _c(0.12, 0.1, 0.08), 1.5),
		"creep_siege_beetle": {"base": "ant_bombardier_beetle", "scale": 1.7, "tier": 1, "shell": _c(0.25, 0.2, 0.1)},
		"creep_bombardier_beetle": {"base": "ant_bombardier_beetle", "scale": 1.0, "tier": 1, "shell": _c(0.06, 0.08, 0.12)},
		# Spiders and arachnids.
		"creep_spiderling": _spi("spider_spiderling", 0.9, _c(0.3, 0.26, 0.2), _c(0.4, 0.34, 0.26)),
		"creep_wolf_spider": _spi("spider_trapdoor", 1.3, _c(0.34, 0.26, 0.18), _c(0.4, 0.3, 0.2), {"hair": 1.5}),
		"creep_tick": _spi("spider_widow", 0.9, _c(0.3, 0.14, 0.1), _c(0.55, 0.15, 0.12), {"abd": Vector3(0.32, 0.26, 0.34)}),
		"creep_whip_scorpion": _spi("spider_giant_tarantula", 1.5, _c(0.14, 0.12, 0.12), _c(0.2, 0.16, 0.16), {"hair": 0.2}),
		"creep_antlion": _spi("spider_trapdoor", 1.2, _c(0.55, 0.45, 0.3), _c(0.62, 0.5, 0.34), {"fang": 2.4}),
		"creep_mite_swarm": _spi("spider_hatchling", 0.8, _c(0.6, 0.15, 0.1), _c(0.8, 0.2, 0.12)),
		# Hoppers and mantises (spider legs, long and thin).
		"creep_cricket": _spi("spider_widow", 1.1, _c(0.3, 0.22, 0.12), _c(0.36, 0.28, 0.14), {"legs": [0.9, 0.9, 1.1, 1.8]}),
		"creep_mole_cricket": _spi("spider_trapdoor", 1.2, _c(0.4, 0.3, 0.18), _c(0.46, 0.34, 0.2), {"hair": 1.2}),
		"creep_mantis_nymph": _spi("spider_widow", 1.1, _c(0.45, 0.65, 0.3), _c(0.5, 0.7, 0.34), {"legs": [1.5, 1.1, 1.0, 1.1]}),
		"creep_giant_mantis": _spi("spider_widow", 2.2, _c(0.36, 0.55, 0.24), _c(0.42, 0.62, 0.28), {"legs": [1.8, 1.2, 1.0, 1.2]}),
		# Flyers.
		"creep_wasp": _fly(1.2, _c(0.14, 0.1, 0.05), _c(1.0, 0.8, 0.1), {"sting": 0.6}),
		"creep_wasp_drone": _fly(0.8, _c(0.18, 0.12, 0.06), _c(0.9, 0.7, 0.1)),
		"creep_raider_wasp": _fly(1.1, _c(0.1, 0.08, 0.05), _c(0.95, 0.6, 0.1), {"jaws": 0.6}),
		"creep_parasitoid_wasp": _fly(1.0, _c(0.08, 0.08, 0.1), _c(0.8, 0.3, 0.1), {"sting": 1.0}),
		"creep_queen_wasp": _fly(2.4, _c(0.3, 0.12, 0.05), _c(1.0, 0.7, 0.1), {"horns": 2, "sting": 0.8}),
		"creep_hornet": _fly(1.4, _c(0.38, 0.16, 0.06), _c(0.95, 0.55, 0.1), {"jaws": 0.7}),
		"creep_hornet_guard": _fly(1.8, _c(0.3, 0.12, 0.05), _c(0.9, 0.5, 0.08), {"jaws": 0.8, "plates": true}),
		"creep_dragonfly": _fly(1.5, _c(0.1, 0.4, 0.45), _c(0.15, 0.55, 0.6), {"wing": 0.8, "abdomen": Vector3(0.04, 0.04, 0.55)}),
		"creep_dragonfly_alpha": _fly(2.6, _c(0.3, 0.1, 0.45), _c(0.45, 0.2, 0.65), {"wing": 0.9, "abdomen": Vector3(0.05, 0.05, 0.6)}),
		"creep_sky_hunter": _fly(3.2, _c(0.4, 0.35, 0.3), _c(0.5, 0.45, 0.4), {"wing": 1.0, "wing_w": 0.5}),
		"creep_mosquito": _fly(0.9, _c(0.2, 0.18, 0.16), _c(0.5, 0.15, 0.12), {"proboscis": 0.5, "leg_len": 0.3}),
		"creep_moth": _fly(1.2, _c(0.55, 0.5, 0.42), _c(0.6, 0.55, 0.45), {"wing": 0.7, "wing_w": 0.45, "wing_alpha": 0.85}),
		"creep_botfly": _fly(0.9, _c(0.4, 0.36, 0.1), _c(0.25, 0.2, 0.08), {"thorax": Vector3(0.09, 0.08, 0.09)}),
		"creep_fly_swarm": _fly(0.7, _c(0.15, 0.2, 0.15), _c(0.2, 0.3, 0.2)),
		"creep_fruit_fly": _fly(0.6, _c(0.6, 0.4, 0.2), _c(0.5, 0.3, 0.15), {"eye_glow": _c(1.0, 0.2, 0.1)}),
		"creep_gnat": _fly(0.5, _c(0.2, 0.2, 0.2), _c(0.3, 0.3, 0.3)),
		"creep_bat": _fly(2.4, _c(0.18, 0.14, 0.14), _c(0.24, 0.2, 0.2), {"wing": 1.0, "wing_w": 0.6, "wing_alpha": 0.95,
			"wing_tint": _c(0.25, 0.2, 0.2)}),
		# Worms and grubs, and the small mammals (rounded grub bodies).
		"creep_bristle_worm": _centi("centipede_scutigera", 1.2, _c(0.6, 0.3, 0.2)),
		"creep_centipede": _centi("centipede_lithobius", 1.6, _c(0.5, 0.2, 0.08)),
		"creep_giant_earthworm": _grub(3.0, _c(0.7, 0.4, 0.38), _c(0.6, 0.32, 0.3), {"length": 1.2}),
		"creep_nematode_swarm": _grub(0.7, _c(0.9, 0.88, 0.8), _c(0.8, 0.78, 0.7), {"length": 0.9}),
		"creep_leech": _grub(1.0, _c(0.18, 0.2, 0.12), _c(0.1, 0.12, 0.08), {"length": 0.8}),
		"creep_mole": _grub(2.6, _c(0.2, 0.16, 0.14), _c(0.8, 0.5, 0.5), {"girth": Vector2(0.3, 0.28)}),
		"creep_shrew": _grub(1.8, _c(0.4, 0.3, 0.24), _c(0.7, 0.5, 0.45), {"girth": Vector2(0.22, 0.2)}),
		"creep_hedgehog": _spi("spider_giant_tarantula", 2.2, _c(0.4, 0.32, 0.22), _c(0.5, 0.42, 0.3), {"hair": 4.0,
			"legs": [0.5, 0.5, 0.5, 0.5]}),
		"creep_toad": _grub(2.2, _c(0.42, 0.45, 0.24), _c(0.36, 0.4, 0.2), {"girth": Vector2(0.36, 0.3), "length": 0.5}),
	}
