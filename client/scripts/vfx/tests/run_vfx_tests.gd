## Headless VFX tests (no window, dummy renderer still parses shaders):
##   godot --headless --path client -s res://scripts/vfx/tests/run_vfx_tests.gd
## Exits 0 when every check passes. VFX_TEST_DATA=/path/to/data checks
## another branch's abilities against this table.
extends "vfx_tests_effects.gd"


func _initialize() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var dir := OS.get_environment("VFX_TEST_DATA")
	_data = DataLoader.load_dir(dir if not dir.is_empty() else DataLoader.default_data_dir())
	_check(_data.is_valid(), "game data loads: %s" % [_data.errors.slice(0, 3)])
	_table = VfxTable.load_table()
	_test_table_is_consistent()
	_test_every_ability_has_vfx()
	_test_shaders_compile()
	await _test_every_effect_builds_and_frees(errors)
	await _test_pool_reuses_nodes()
	await _test_caps_and_priority()
	await _test_quality_tiers()
	await _test_camera_culling()
	await _test_event_dispatch()
	await _test_projectile_trails()
	await _test_auras_follow_learned()
	await _test_quality_setting_persists()
	if errors.count > 0:
		_fails.append("engine/script errors: %d, last: %s" % [errors.count, errors.last])
	for f in _fails:
		print("  FAIL  ", f)
	print("vfx tests: %s (%d checks, %d failures)" % ["ok" if _fails.is_empty() else "FAILED", _checks, _fails.size()])
	quit(0 if _fails.is_empty() else 1)


# --- Dispatch from a (fake) event stream ---

func _test_event_dispatch() -> void:
	var f := _world_fixture()
	var m: VfxManager = f["m"]
	var hero: Entity = f["hero"]
	var foe: Entity = f["foe"]
	var model: FakeModel = f["model"]
	var heard: Array = []
	m.cast_animation.connect(func(id: int, kind: String) -> void: heard.append([id, kind]))
	var spray := "queen_formic_spray" if _data.abilities.has("queen_formic_spray") else ""
	var jelly := "queen_royal_jelly" if _data.abilities.has("queen_royal_jelly") else ""
	if spray.is_empty() or jelly.is_empty():
		print("  note: queen abilities missing in data, dispatch test skipped")
		return
	# Wind-up: glow on the caster and the model's cast hook.
	_send(m, [_ev("cast_started", {"id": hero.id, "ability": spray, "target": -1, "pos": foe.position, "ticks": 6})])
	_check(m.keyed("cast|%d" % hero.id) != null, "cast_started -> cast glow on the caster")
	_check(model.casts.is_empty(), "play_cast is left to combat_fx.gd: %s" % [model.casts])
	_check(heard == [[hero.id, "spit"]], "cast_animation signal")
	# Release: glow fades, missile flies to the point, the area lands after it.
	var played: int = m.stats["played"]
	_send(m, [_ev("ability_cast", {"id": hero.id, "player": 0, "ability": spray, "level": 1, "target": -1,
		"pos": foe.position, "radius": Fixed.from_float(2.0)})])
	_check(m.pool("acid_lob") != null and m.pool("acid_lob").active_count() == 1, "missile to the point")
	_check(m.pool("acid_mist") != null and m.pool("acid_mist").active_count() == 1, "area effect queued")
	_check(m.pool("acid_mist").nodes[0].age < 0.0, "area waits for the missile to land")
	_check(m.stats["played"] == played + 2, "two effects for the release")
	_run(m, 1.0)
	_check(m.keyed("cast|%d" % hero.id) == null, "cast glow released")
	# Unit-target spell: missile plus a delayed hit.
	_send(m, [_ev("ability_cast", {"id": hero.id, "player": 0, "ability": jelly, "level": 1, "target": foe.id,
		"pos": foe.position, "radius": 0})])
	_check(m.pool("heal_glob").active_count() == 1, "unit-target missile")
	# The same cast seen with heal_spit (healer branch) shows one glob, not two.
	_run(m, 2.0)
	_send(m, [_ev("ability_cast", {"id": hero.id, "player": 0, "ability": jelly, "level": 1, "target": foe.id,
		"pos": foe.position, "radius": 0}),
		_ev("heal_spit", {"source": hero.id, "target": foe.id, "amount": 50, "ability": jelly})])
	_check(m.pool("heal_glob").active_count() == 1, "heal_spit owns the missile (no double)")
	# Self-cast AoE (stomp): the event's pos is (0, 0); the area goes on the caster.
	if _data.abilities.has("spider_tarantula_stomp"):
		(f["views"] as FakeViews).positions[hero.id] = Vector3(7, 0, 3)
		_send(m, [_ev("ability_cast", {"id": hero.id, "player": 0, "ability": "spider_tarantula_stomp", "level": 1,
			"target": -1, "pos": Vector2i.ZERO, "radius": Fixed.from_float(2.5)})])
		var wave: VfxEffect = m.pool("quake_wave").nodes[0] if m.pool("quake_wave") != null else null
		_check(wave != null and wave.position.is_equal_approx(Vector3(7, 0, 3)), "self-cast area centres on the caster")
		(f["views"] as FakeViews).positions[hero.id] = Vector3.ZERO
	# Buffs: stun icon until expiry, slow icon, motes, refresh instead of stacking.
	_send(m, [_ev("buff_applied", {"id": foe.id, "ability": "spider_tarantula_stomp", "type": "stun", "stat": "", "ticks": 40})])
	var stun := m.keyed("buff|%d|spider_tarantula_stomp|stun|" % foe.id)
	_check(stun != null and stun.effect_id == "status_stun", "stun -> status icon")
	_send(m, [_ev("buff_applied", {"id": foe.id, "ability": "spider_tarantula_stomp", "type": "stun", "stat": "", "ticks": 40})])
	_check(m.pool("status_stun").active_count() == 1, "re-applied stun refreshes, no second icon")
	_check(stun.lifetime > 0.0, "refreshed")
	_send(m, [_ev("buff_expired", {"id": foe.id, "ability": "spider_tarantula_stomp", "type": "stun"})])
	_run(m, 1.0)
	_check(not stun.active, "buff_expired ends the icon")
	# A sim that sends "buff_type" is honoured; a cocoon (stun + dot, no stat)
	# without it shows both.
	_send(m, [_ev("buff_applied", {"id": hero.id, "ability": "spider_tarantula_stomp", "buff_type": "root", "stat": "", "ticks": 40})])
	_check(m.keyed("buff|%d|spider_tarantula_stomp|root|" % hero.id) != null, "buff_type field picks the kind")
	if _data.abilities.has("matriarch_cocoon"):
		_send(m, [_ev("buff_applied", {"id": foe.id, "ability": "matriarch_cocoon", "type": "stun", "stat": "", "ticks": 60}),
			_ev("buff_applied", {"id": foe.id, "ability": "matriarch_cocoon", "type": "dot", "stat": "", "ticks": 60})])
		_check(m.keyed("buff|%d|matriarch_cocoon|stun|" % foe.id) != null, "cocoon -> stun icon")
		_check(m.keyed("buff|%d|matriarch_cocoon|dot|" % foe.id) != null, "cocoon -> dot motes")
		_check(m.pool("status_stun").active_count() == 1, "two cocoon events, one stun icon")
	if _data.abilities.has("spider_web_shot"):
		_send(m, [_ev("buff_applied", {"id": foe.id, "ability": "spider_web_shot", "type": "stat_mod", "stat": "speed", "ticks": 60})])
		_check(m.pool("status_slow") != null and m.pool("status_slow").active_count() == 1, "slow debuff -> slow icon")
	if _data.abilities.has("ant_major_shield_wall"):
		_send(m, [_ev("buff_applied", {"id": hero.id, "ability": "ant_major_shield_wall", "type": "stat_mod", "stat": "armor", "ticks": 60})])
		var motes := m.keyed("buff|%d|ant_major_shield_wall|stat_mod|armor" % hero.id)
		_check(motes != null and motes.color == _table.stat_color("armor"), "armor buff -> motes in the armor colour")
	# Hero moments, heals, summons, eggs, deaths.
	_send(m, [_ev("hero_level_up", {"id": hero.id, "player": 0, "level": 2, "points": 1, "unlocks": []}),
		_ev("hero_transformed", {"id": hero.id, "player": 0, "from_type": "a", "to_type": "b", "form": "X", "level": 5}),
		_ev("healed", {"id": hero.id, "amount": 20, "ability": jelly, "source": hero.id}),
		_ev("healed", {"id": hero.id, "amount": 20, "ability": jelly, "source": hero.id}),
		_ev("heal_pulse", {"source": hero.id, "pos": hero.position, "radius": Fixed.from_float(3.0), "amount": 10, "ability": jelly}),
		_ev("summoned", {"id": foe.id, "unit": "x", "source": hero.id}),
		_ev("egg_laid", {"player": 0, "pos": hero.position, "unit": "x", "ticks": 40}),
		_ev("egg_hatched", {"id": foe.id, "player": 0, "unit": "x", "pos": hero.position}),
		_ev("died", {"id": 999, "type_id": "spider_widow", "kind": Entity.Kind.UNIT, "owner": 1, "killer": hero.id, "pos": foe.position}),
		_ev("some_future_event", {"id": hero.id})])
	for id in ["level_up_column", "transform_burst", "heal_sparkle", "heal_pulse", "summon_splash", "egg_splat", "death_ichor"]:
		_check(m.pool(id) != null and m.pool(id).active_count() >= 1, "%s played from its event" % id)
	_check(m.pool("heal_sparkle").active_count() == 1, "heal sparkles throttled per unit")
	var ichor: VfxEffect = m.pool("death_ichor").nodes[0]
	_check(ichor.color == _table.ichor_color("spider_widow"), "death ichor in the spider colour")
	# Cancel calls the model's stop hook.
	_send(m, [_ev("cast_started", {"id": hero.id, "ability": spray, "target": -1, "pos": foe.position, "ticks": 6}),
		_ev("cast_cancelled", {"id": hero.id, "ability": spray})])
	_check(model.stops == 1, "cast_cancelled -> model.stop_cast()")
	# Anchored effects let go when their unit disappears.
	_send(m, [_ev("buff_applied", {"id": foe.id, "ability": "spider_tarantula_stomp", "type": "stun", "stat": "", "ticks": 400})])
	var held := m.keyed("buff|%d|spider_tarantula_stomp|stun|" % foe.id)
	foe.alive = false
	_run(m, 1.0)
	_check(held != null and not held.active, "effects on a dead unit fade out")
	m.queue_free()
	(f["views"] as Node).queue_free()
	await process_frame


func _test_projectile_trails() -> void:
	var f := _world_fixture()
	var m: VfxManager = f["m"]
	var hero: Entity = f["hero"]
	var foe: Entity = f["foe"]
	_send(m, [_ev("projectile_spawned", {"projectile": 7, "attacker": foe.id, "target": hero.id, "pos": foe.position,
		"aim": hero.position, "speed": 100, "homing": true, "target_air": false, "damage_type": "poison",
		"attacker_type": "spider_widow"}),
		_ev("projectile_spawned", {"projectile": 8, "attacker": foe.id, "target": hero.id, "pos": foe.position,
		"aim": hero.position, "speed": 100, "homing": true, "target_air": false, "damage_type": "fire",
		"attacker_type": "some_new_unit"})])
	_check(m.pool("poison_trail").active_count() == 1, "widow shot -> poison trail (by unit)")
	_check(m.pool("ember_trail").active_count() == 1, "unknown unit, fire damage -> ember trail (by damage type)")
	var trail: VfxEffect = m.pool("poison_trail").nodes[0]
	trail.call("push", Vector3(2, 0.6, 0), 0.1)
	_run(m, 0.2)
	_check(trail.position.distance_to(Vector3(2, 0.6, 0)) < 0.01, "trail head follows pushed sim positions")
	_send(m, [_ev("projectile_impact", {"projectile": 7, "attacker": foe.id, "target": hero.id, "pos": hero.position,
		"hit": true, "expired": false}),
		_ev("projectile_impact", {"projectile": 8, "attacker": foe.id, "target": hero.id, "pos": hero.position,
		"hit": false, "expired": true})])
	_check(trail.get("landed") == true, "impact lands the trail")
	_check(m.pool("poison_splash").active_count() == 1, "impact splash in the shot's style")
	_check(m.pool("spark_hit") != null and m.pool("spark_hit").active_count() == 1, "fizzled shot -> small spark")
	_run(m, 2.0)
	_check(not trail.active, "landed trail lingers, then ends")
	m.queue_free()
	(f["views"] as Node).queue_free()
	await process_frame


func _test_auras_follow_learned() -> void:
	var f := _world_fixture()
	var m: VfxManager = f["m"]
	var hero: Entity = f["hero"]
	var w: World = f["w"]
	var aura := ""
	for aid in w.abilities.abilities_of(hero):
		if w.data.abilities[aid].is_aura() and w.abilities.level_of(hero, aid) > 0:
			aura = aid
	if aura.is_empty():
		print("  note: no innate aura on the test hero, aura test skipped")
		return
	_send(m, [])
	var ring := m.keyed("aura|%d|%s" % [hero.id, aura])
	_check(ring != null and ring.effect_id == "aura_circle", "learned aura -> ground circle")
	_check(ring != null and is_equal_approx(ring.radius, Fixed.to_float(w.data.abilities[aura].radius)), "circle at aura radius")
	(f["views"] as FakeViews).positions[hero.id] = Vector3(3, 0, 4)
	_run(m, 0.05)
	_check(ring.position.is_equal_approx(Vector3(3, 0, 4)), "aura follows the hero")
	hero.alive = false
	_run(m, 1.0)
	_check(not ring.active, "aura ends with its hero")
	m.queue_free()
	(f["views"] as Node).queue_free()
	await process_frame


func _test_quality_setting_persists() -> void:
	var old := Settings.path
	Settings.path = "user://vfx_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	_check(VfxQuality.load_tier() == VfxQuality.DEFAULT, "default tier without a file")
	VfxQuality.save_tier(VfxQuality.Tier.LOW)
	_check(VfxQuality.load_tier() == VfxQuality.Tier.LOW, "tier round-trips")
	VfxQuality.save_tier(99)
	_check(VfxQuality.load_tier() == VfxQuality.Tier.HIGH, "out-of-range tier clamps")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = old
	await process_frame
