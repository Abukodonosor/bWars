## Table and effect tests of the headless VFX suite; run_vfx_tests.gd extends
## this and calls them.
extends "vfx_tests_base.gd"


# --- Table ---

func _test_table_is_consistent() -> void:
	_check(_table.errors.is_empty(), "vfx_table errors: %s" % [_table.errors])
	for id: String in _table.effects():
		var e: Dictionary = _table.effect(id)
		_check(int(e.get("cap", 0)) > 0, "%s has a positive cap" % id)
		_check(int(e.get("priority", -1)) in [0, 1, 2, 3], "%s priority in 0..3" % id)
	for k in ["acid", "poison", "fire", "silk", "heal", "regen"]:
		_check(_table.has_color(k), "palette has the %s colour" % k)


## Every ability id in data gets a visual: its own entry or the generic one,
## and every slot its shape needs resolves to a real effect.
func _test_every_ability_has_vfx() -> void:
	_check(not _data.abilities.is_empty(), "data has abilities")
	var generic := 0
	for id: String in _data.abilities:
		var a: GameData.AbilityDef = _data.abilities[id]
		if not _table.has_ability(id):
			generic += 1
		_check(_table.has_color(_table.ability_color_name(a)), "%s: colour resolves" % id)
		var slots: Array[String] = []
		if a.is_aura():
			slots.append("aura")
		for slot in VfxTable.SLOTS:
			var fx := _table.ability_slot(a, slot)
			if not fx.is_empty():
				_check(_table.effects().has(fx), "%s.%s -> unknown effect %s" % [id, slot, fx])
		for slot in slots:
			_check(not _table.ability_slot(a, slot).is_empty(), "%s has a %s effect" % [id, slot])
		if not a.is_passive() and not a.is_aura():
			var any := false
			for slot in VfxTable.SLOTS:
				any = any or not _table.ability_slot(a, slot).is_empty()
			_check(any, "%s (castable) has at least one effect" % id)
	if generic > 0:
		print("  note: %d abilities use the generic fallback" % generic)
	# A brand-new ability with no entry falls back to the generic block.
	var fake := GameData.AbilityDef.new()
	fake.id = "zz_new_nuke"
	fake.kind = "target"
	fake.target = "unit"
	_check(_table.ability_slot(fake, "cast") == str(_table.raw["generic"]["cast"]), "generic cast fallback")
	_check(_table.ability_slot(fake, "missile") == str(_table.raw["generic"]["missile"]), "generic missile fallback")
	_check(_table.ability_slot(fake, "area").is_empty(), "no area without radius")


func _test_shaders_compile() -> void:
	for f in ["ground_fx", "billboard_fx", "beam_fx"]:
		var s: Shader = load("res://assets/vfx/shaders/%s.gdshader" % f)
		_check(s != null and not s.get_shader_uniform_list().is_empty(), "shader %s compiles" % f)


# --- Effects ---

func _test_every_effect_builds_and_frees(errors: ErrorCounter) -> void:
	var before := errors.count
	for tier in [VfxQuality.Tier.LOW, VfxQuality.Tier.MEDIUM, VfxQuality.Tier.HIGH]:
		var m := _manager(tier)
		for id: String in _table.effects():
			var ctx := {"pos": Vector3(1, 0, 2), "color": Color.GREEN, "radius": 2.0}
			if _table.effect(id)["script"].begins_with("trail_"):
				ctx.merge({"from": Vector3(0, 0.6, 0), "to": Vector3(4, 0.6, 0), "flight": 0.3})
			var n := m.play(id, ctx)
			_check(n != null, "%s plays at tier %d" % [id, tier])
			if n == null:
				continue
			_check(n.get_script().resource_path == _table.script_path(id), "%s uses its own script" % id)
			_check(n.get_child_count() > 0, "%s built child nodes" % id)
		_run(m, 0.5)
		# Trails flown by projectiles never land on their own: land them.
		for id: String in _table.effects():
			var p := m.pool(id)
			for n in p.nodes:
				if n.active and n.lifetime == INF and n.has_method("land"):
					n.call("land", Vector3.ZERO)
		_run(m, 8.0)
		_check(m.active_count() == 0, "tier %d: every effect finishes (still %d)" % [tier, m.active_count()])
		m.queue_free()
		await process_frame
	await process_frame
	_check(errors.count == before, "effects build, run and free without errors")


func _test_pool_reuses_nodes() -> void:
	var m := _manager()
	var first := m.play("aoe_ring", {"pos": Vector3.ZERO, "radius": 2.0})
	_run(m, 2.0)
	_check(not first.active, "finished effect goes idle")
	var second := m.play("aoe_ring", {"pos": Vector3(3, 0, 3), "radius": 1.0})
	_check(second == first, "the idle node is reused")
	_check(m.pool("aoe_ring").created == 1, "pool built one node, not two")
	_run(m, 2.0)
	var count := m.get_child_count()
	for i in 20:
		m.play("aoe_ring", {"pos": Vector3.ZERO})
		_run(m, 1.0)
	_check(m.get_child_count() == count, "repeated plays add no nodes")
	# Steady state allocates no objects per frame (only Variants on the stack).
	for i in 10:
		m.play("buff_motes", {"pos": Vector3(i, 0, 0), "duration": 60.0})
		m.play("aura_circle", {"pos": Vector3(0, 0, i), "duration": 60.0})
	_run(m, 0.5)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	_run(m, 2.0)
	_check(Performance.get_monitor(Performance.OBJECT_COUNT) == objects, "no objects created per frame")
	m.queue_free()
	await process_frame


func _test_caps_and_priority() -> void:
	var m := _manager()
	var cap := int(_table.effect("spark_hit")["cap"])
	for i in cap + 5:
		m.play("spark_hit", {"pos": Vector3(i, 0, 0)})
	_check(m.pool("spark_hit").nodes.size() == cap, "per-effect cap holds (%d)" % cap)
	_check(m.pool("spark_hit").active_count() == cap, "full pool recycles its oldest")
	_check(m.stats["stolen"] >= 5, "oldest were stolen")
	m.clear()
	# Global budget: fill with priority-1 buffs, then try cheaper and pricier ones.
	m._tier_cfg = {"particles": 1.0, "lights": true, "max_active": 6, "cull_distance": 0.0, "min_priority": 0}
	for i in 6:
		m.play("buff_motes", {"pos": Vector3(i, 0, 0), "duration": 10.0})
	_check(m.active_count() == 6, "budget filled")
	var dropped: int = m.stats["dropped"]
	_check(m.play("dust_puff", {"pos": Vector3.ZERO}) == null, "priority 0 cannot steal from priority 1")
	_check(m.stats["dropped"] == dropped + 1, "drop counted")
	var big := m.play("level_up_column", {"pos": Vector3.ZERO})
	_check(big != null, "priority 3 steals a budget slot")
	_check(m.active_count() == 6, "global cap still holds")
	m.queue_free()
	await process_frame


func _test_quality_tiers() -> void:
	var amounts := []
	for tier in [VfxQuality.Tier.LOW, VfxQuality.Tier.MEDIUM, VfxQuality.Tier.HIGH]:
		var cfg := _table.quality_tier(tier)
		_check(not cfg.is_empty(), "tier %d configured" % tier)
		var m := _manager(tier)
		var n := m.play("level_up_column", {"pos": Vector3.ZERO})
		var parts := 0
		var lights := 0
		for c in n.get_children():
			if c is GPUParticles3D:
				parts += (c as GPUParticles3D).amount
			if c is OmniLight3D:
				lights += 1
		amounts.append(parts)
		_check((lights > 0) == bool(cfg["lights"]), "tier %d lights %s" % [tier, cfg["lights"]])
		if int(cfg["min_priority"]) > 0:
			_check(m.play("dust_puff", {"pos": Vector3.ZERO}) == null, "low tier skips priority-0 cosmetics")
		m.queue_free()
		await process_frame
	_check(amounts[0] < amounts[1] and amounts[1] < amounts[2], "particle counts grow with tier: %s" % [amounts])
	# Switching tiers rebuilds pools for the new tier.
	var m2 := _manager(VfxQuality.Tier.HIGH)
	m2.play("cast_flash", {"pos": Vector3.ZERO})
	m2.set_tier(VfxQuality.Tier.LOW)
	_check(m2.pool("cast_flash") == null and m2.active_count() == 0, "set_tier drops old pools")
	var low := m2.play("cast_flash", {"pos": Vector3.ZERO})
	_check(low.quality == VfxQuality.Tier.LOW and not low.lights_enabled, "rebuilt for the low tier")
	m2.queue_free()
	await process_frame


func _test_camera_culling() -> void:
	var m := _manager(VfxQuality.Tier.LOW)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0, 20, 0)
	m.camera = cam
	var cull := float(_table.quality_tier(VfxQuality.Tier.LOW)["cull_distance"])
	_check(m.play("aoe_ring", {"pos": Vector3(5, 0, 5)}) != null, "near effect plays")
	_check(m.play("aoe_ring", {"pos": Vector3(cull * 2.0, 0, 0)}) == null, "far effect is culled")
	_check(m.stats["culled"] == 1, "cull counted")
	var n := m.play("buff_motes", {"pos": Vector3(1, 0, 1), "duration": 5.0})
	cam.global_position = Vector3(cull * 3.0, 20, 0)
	_run(m, 0.1)
	_check(n.active and not n.visible, "running effect hides when the camera moves away")
	cam.queue_free()
	m.queue_free()
	await process_frame
