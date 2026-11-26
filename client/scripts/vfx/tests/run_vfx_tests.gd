## Headless VFX tests (no window, dummy renderer still parses shaders):
##   godot --headless --path client -s res://scripts/vfx/tests/run_vfx_tests.gd
## Exits 0 when every check passes. VFX_TEST_DATA=/path/to/data checks
## another branch's abilities against this table.
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Entity = preload("res://sim/entity.gd")
const VfxTable = preload("res://scripts/vfx/vfx_table.gd")
const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")
const VfxQuality = preload("res://scripts/vfx/vfx_quality.gd")
const Settings = preload("res://scripts/settings.gd")

const FRAME := 1.0 / 60.0

var _fails: Array[String] = []
var _checks := 0
var _data: GameData
var _table: VfxTable


class ErrorCounter extends Logger:
	var count := 0
	var last := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s (%s:%d in %s)" % [rationale if rationale else code, file, line, function]


## Stand-in for entity_views.gd: positions by id, a model that records casts.
class FakeViews extends Node:
	var positions := {}
	var models := {}

	func interpolated_position(id: int) -> Variant:
		return positions.get(id)

	func bar_anchor(id: int) -> Variant:
		var p: Variant = positions.get(id)
		return (p as Vector3) + Vector3(0, 1.2, 0) if p != null else null

	func model_of(id: int) -> Node3D:
		return models.get(id)


class FakeModel extends Node3D:
	var casts: Array[String] = []
	var stops := 0

	func play_cast(kind: String) -> void:
		casts.append(kind)

	func stop_cast() -> void:
		stops += 1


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


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails.append(what)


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

func _manager(tier := VfxQuality.Tier.HIGH) -> VfxManager:
	var m := VfxManager.new()
	m.table = _table
	m.tier = tier
	m.set_process(false)
	root.add_child(m)
	return m


func _run(m: VfxManager, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		m._process(FRAME)
		t += FRAME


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


# --- Dispatch from a (fake) event stream ---

func _world_fixture() -> Dictionary:
	var w := World.new(_data, 1, 2)
	var hero_type := "hero_queen_ant" if _data.units.has("hero_queen_ant") else str(_data.units.keys()[0])
	var unit_type := "ant_spitter" if _data.units.has("ant_spitter") else str(_data.units.keys()[0])
	var hero := w.spawn_unit(hero_type, 0, Vector2i(0, 0))
	var foe := w.spawn_unit(unit_type, 1, Vector2i(Fixed.from_float(5.0), 0))
	var views := FakeViews.new()
	root.add_child(views)
	for e: Entity in [hero, foe]:
		views.positions[e.id] = Vector3(Fixed.to_float(e.position.x), 0, Fixed.to_float(e.position.y))
	var model := FakeModel.new()
	views.add_child(model)
	views.models[hero.id] = model
	var m := _manager()
	m.world = w
	m.views = views
	return {"w": w, "hero": hero, "foe": foe, "views": views, "model": model, "m": m}


## Built exactly like world._event(): fields never overwrite "type".
func _ev(type: String, fields: Dictionary) -> Dictionary:
	var ev := {"type": type, "tick": 0}
	ev.merge(fields)
	return ev


func _send(m: VfxManager, evs: Array) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(evs)
	m.on_events(typed)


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
