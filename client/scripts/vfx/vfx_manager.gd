## Spell and event VFX: turns sim events into pooled visual effects.
## Read-only with respect to the sim; game.gd calls on_events(world.events)
## after each step, like combat_fx.gd. Which effect plays for what lives in
## client/assets/vfx/vfx_table.json; this file only routes, pools, caps and
## culls. See docs/VFX.md.
##
## Budget rules: every effect id has a pool capped by its table "cap" (a full
## pool reuses its oldest node); all effects together are capped by the
## quality tier's max_active, where a new effect may steal the oldest of the
## lowest-priority running effects (never one with higher priority). Effects
## farther than the tier's cull_distance from the camera are not started and
## are hidden while far. _process allocates nothing.
extends Node3D

## Fired with every cast animation request (also when no model implements
## play_cast), so other systems can listen instead of duck-typing models.
signal cast_animation(entity_id: int, kind: String)

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const VfxTable = preload("res://scripts/vfx/vfx_table.gd")
const VfxPool = preload("res://scripts/vfx/vfx_pool.gd")
const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")
const VfxQuality = preload("res://scripts/vfx/vfx_quality.gd")

const TICK_SECONDS := 1.0 / Fixed.TICK_RATE
## Missiles and trails fly at about mid-body height; higher at flyers.
const LAUNCH_HEIGHT := 0.6
const AIR_HEIGHT := 1.8
## Height above the model's top for status icons when the view has no anchor.
const ICON_HEIGHT := 1.6
## Heal sparkles on one unit are throttled (regen ticks would spam them).
const HEAL_SPARKLE_GAP := 0.35
## Auras are rescanned this often (sim ticks): learning one or dying shows up
## within a few frames, without walking every entity every tick.
const AURA_SCAN_TICKS := 10
## Untimed buffs (ticks <= 0) still end on buff_expired or death; this bounds
## them if neither ever arrives.
const UNTIMED_BUFF_SECONDS := 30.0
const DEFAULT_MISSILE_SPEED := 14.0

var world: World
## entity_views.gd (or a test double with interpolated_position, bar_anchor, model_of).
var views: Node
## Culling reference; null disables distance culling.
var camera: Camera3D
var table: VfxTable
var tier: int = VfxQuality.Tier.HIGH
## Combat projectile trails/impacts and unit/building death effects. The game
## turns these off because combat_fx.gd draws them; tests keep them on.
var combat_projectiles := true
var death_puffs := true
## Fog of war: (Entity) -> bool for entity-anchored effects and
## (Vector2i sim point) -> bool for effects at a point. Unset = all visible.
var shows: Callable = Callable()
var point_shown: Callable = Callable()

## Counters for tests and a future debug overlay.
var stats := {"played": 0, "culled": 0, "dropped": 0, "stolen": 0}

var _tier_cfg: Dictionary = {}
var _pools: Dictionary = {}
var _active: Array[VfxEffect] = []
var _serial := 0
## key -> effect, for effects ended by a later event (casts, buffs, auras).
var _keyed: Dictionary = {}
## projectile id -> {"fx": effect, "style": Dictionary}
var _trails: Dictionary = {}
var _heal_sources: Dictionary = {}
var _last_sparkle: Dictionary = {}
var _aura_seen: Dictionary = {}
var _clock := 0.0
var _steps := 0


func _ready() -> void:
	if table == null:
		table = VfxTable.load_table()
		for e in table.errors:
			push_warning("vfx_table: " + e)
	_tier_cfg = table.quality_tier(tier)


func active_count() -> int:
	return _active.size()


func pool(effect_id: String) -> VfxPool:
	return _pools.get(effect_id)


## Rebuilds every pool for a new tier (particle counts and lights are fixed
## per node at build time).
func set_tier(t: int) -> void:
	clear()
	for p: VfxPool in _pools.values():
		p.free_all()
	_pools.clear()
	tier = clampi(t, VfxQuality.Tier.LOW, VfxQuality.Tier.HIGH)
	_tier_cfg = table.quality_tier(tier)


## Stops every running effect (match end, tier change).
func clear() -> void:
	for n in _active:
		n.stop()
	_active.clear()
	_keyed.clear()
	_trails.clear()


## Starts effect `effect_id`. ctx keys: pos (Vector3) or anchor (entity id),
## offset, color, radius, duration, delay, key, plus effect-specific ones
## (from/to/flight for missiles, shape for icons). Returns the node or null
## when dropped (unknown id, priority under the tier floor, culled, or over
## budget with nothing cheaper to steal).
func play(effect_id: String, ctx: Dictionary) -> VfxEffect:
	var entry: Dictionary = table.effect(effect_id)
	if entry.is_empty():
		return null
	var prio := int(entry.get("priority", 1))
	if prio < int(_tier_cfg.get("min_priority", 0)):
		stats["dropped"] += 1
		return null
	if not ctx.has("pos"):
		var at: Variant = _anchor_pos(int(ctx.get("anchor", -1)))
		if at == null:
			return null
		ctx["pos"] = at
	if not _fog_allows(ctx):
		stats["culled"] += 1
		return null
	if _too_far(ctx["pos"], prio):
		stats["culled"] += 1
		return null
	var p := _pool(effect_id)
	var n := p.acquire()
	if n == null:
		n = p.oldest_active()
		if n == null:
			return null
		_retire(n)
		stats["stolen"] += 1
	elif _active.size() >= int(_tier_cfg.get("max_active", 128)):
		var victim := _cheapest(prio)
		if victim == null:
			stats["dropped"] += 1
			return null
		_retire(victim)
		stats["stolen"] += 1
	if ctx.has("key"):
		var old: VfxEffect = _keyed.get(ctx["key"])
		if old != null and old.active and old != n:
			_retire(old)
	_serial += 1
	n.serial = _serial
	n.start(ctx)
	_active.append(n)
	if not n.key.is_empty():
		_keyed[n.key] = n
	stats["played"] += 1
	return n


func keyed(key: String) -> VfxEffect:
	var n: VfxEffect = _keyed.get(key)
	return n if n != null and n.active and n.key == key else null


func _process(delta: float) -> void:
	_clock += delta
	var cull := float(_tier_cfg.get("cull_distance", 0.0))
	var write := 0
	for i in _active.size():
		var n := _active[i]
		if n.anchor_id >= 0:
			var at: Variant = _anchor_pos(n.anchor_id)
			if at == null:
				n.anchor_id = -1
				n.release()
			else:
				n.position = (at as Vector3) + n.anchor_offset
				var e := world.get_entity(n.anchor_id) if world != null else null
				if e != null and e.hidden:
					n.release()
		if n.tick(delta):
			if n.age >= 0.0:
				var seen := true
				if camera != null and cull > 0.0:
					seen = camera.global_position.distance_to(n.position) <= cull * _reach(n.priority)
				# Buffs and auras on a unit that walks into fog hide, then return.
				if seen and n.anchor_id >= 0 and shows.is_valid() and world != null:
					var fe := world.get_entity(n.anchor_id)
					seen = fe == null or bool(shows.call(fe))
				n.visible = seen
			_active[write] = n
			write += 1
		else:
			if _keyed.get(n.key) == n:
				_keyed.erase(n.key)
			n.stop()
	_active.resize(write)


## Call with world.events after each sim step.
func on_events(events: Array[Dictionary]) -> void:
	_steps += 1
	_heal_sources.clear()
	for ev in events:
		var t: String = ev["type"]
		if t == "heal_spit" or t == "heal_pulse":
			_heal_sources[ev["source"]] = true
	for ev in events:
		match ev["type"]:
			"cast_started":
				_on_cast_started(ev)
			"cast_cancelled", "channel_interrupted", "channel_finished":
				var c := keyed("cast|%d" % ev["id"])
				if c != null:
					c.release()
				_model_call(ev["id"], "stop_cast", "")
			"ability_cast":
				_on_ability_cast(ev)
			"channel_tick":
				var a := _def(ev["ability"])
				var center: Variant = _area_center(a, ev, ev["id"]) if a != null else null
				if center != null:
					_play_slot(a, "channel", {"pos": center,
						"radius": Fixed.to_float(a.radius), "color": table.ability_color(a)})
			"ability_damage":
				var a := _def(ev["ability"])
				if a != null and table.ability_slot(a, "missile").is_empty():
					_play_slot(a, "hit", {"anchor": ev["id"], "color": table.ability_color(a)})
			"buff_applied":
				_on_buff(ev)
			"buff_expired":
				_end_buff(ev)
			"healed":
				_on_healed(ev)
			"heal_spit":
				_missile(_event_effect("heal_spit"), ev["source"], ev["target"], _heal_color(ev), 0.0)
			"heal_pulse", "heal_zone_started":
				var ent := table.event_entry(ev["type"])
				var ctx := {"pos": EntityViews.to_3d(ev["pos"]), "radius": maxf(Fixed.to_float(ev["radius"]), 1.0),
					"color": _heal_color(ev)}
				if ev.has("ticks"):
					ctx["duration"] = ev["ticks"] * TICK_SECONDS
				play(str(ent.get("effect", "")), ctx)
			"zone_ignited":
				# Burning zone (sim/ignition.gd): a flare, then fire for its burn time.
				var at := EntityViews.to_3d(ev["pos"])
				var r := maxf(Fixed.to_float(ev["radius"]), 1.0)
				play("ember_burst", {"pos": at, "radius": r * 1.5, "color": table.color("fire")})
				play(str(table.event_entry("zone_ignited").get("effect", "")), {"pos": at, "radius": r,
					"color": table.color("fire"), "duration": ev["ticks"] * TICK_SECONDS})
			"zone_extinguished", "zone_burnt_out":
				_play_event(ev["type"], {"pos": EntityViews.to_3d(ev["pos"])})
			"projectile_spawned":
				if combat_projectiles:
					_on_projectile_spawned(ev)
			"projectile_impact":
				if combat_projectiles:
					_on_projectile_impact(ev)
			"died":
				if death_puffs:
					_on_died(ev)
			"summoned", "hero_level_up", "hero_revived", "hero_transformed", "dashed", "knocked_back", "taunt_applied":
				_play_event(ev["type"], {"anchor": ev["id"]})
			"burrowed", "unburrowed":
				var at: Variant = _anchor_pos(ev["id"])
				if at != null:
					_play_event(ev["type"], {"pos": at})
			"attach_started", "attach_ended":
				# Parasite riders (sim/attach.gd): a blood puff on the host.
				_play_event(ev["type"], {"anchor": ev["host"]})
			"plague_spread":
				_play_event(ev["type"], {"anchor": ev["to"]})
			"egg_laid", "egg_hatched":
				_play_event(ev["type"], {"pos": EntityViews.to_3d(ev["pos"])})
	_update_trails()
	if _steps % AURA_SCAN_TICKS == 1:
		_scan_auras()


# --- Abilities ---

func _on_cast_started(ev: Dictionary) -> void:
	var a := _def(ev["ability"])
	if a == null:
		return
	cast_animation.emit(ev["id"], table.cast_anim(a))
	if int(ev["ticks"]) <= 0:
		return
	_play_slot(a, "cast", {"anchor": ev["id"], "duration": ev["ticks"] * TICK_SECONDS + 0.15,
		"color": table.ability_color(a), "key": "cast|%d" % ev["id"], "radius": _body_radius(ev["id"])})


func _on_ability_cast(ev: Dictionary) -> void:
	var a := _def(ev["ability"])
	if a == null:
		return
	var c := table.ability_color(a)
	var caster: int = ev["id"]
	var cast_fx := keyed("cast|%d" % caster)
	if cast_fx != null:
		cast_fx.release()
	_play_slot(a, "release", {"anchor": caster, "color": c})
	# Heal abilities also emit heal_spit / heal_pulse (sim/abilities.gd); those
	# events own the missile and pulse so a heal never shows twice.
	if _heal_sources.has(caster):
		return
	var flight := 0.0
	var missile := table.ability_slot(a, "missile")
	var target: int = ev["target"]
	if not missile.is_empty():
		if target >= 0 and target != caster:
			flight = _missile(missile, caster, target, c, 0.0)
		elif a.needs_point():
			flight = _missile_to_point(missile, caster, EntityViews.to_3d(ev["pos"]), c)
	if target >= 0 and target != caster and not missile.is_empty():
		_play_slot(a, "hit", {"anchor": target, "color": c, "delay": flight})
	if int(ev["radius"]) > 0:
		var center: Variant = _area_center(a, ev, caster)
		if center == null:
			return
		var ctx := {"pos": center, "radius": Fixed.to_float(ev["radius"]),
			"color": c, "delay": flight}
		var area := table.ability_slot(a, "area")
		if bool(table.effect(area).get("zone", false)):
			ctx["duration"] = _ability_seconds(a, int(ev["level"]))
		_play_slot(a, "area", ctx)


## Where an ability's area lands, by the sim's rule (abilities.gd _targets):
## the cast point for point spells, else the target unit, else the caster.
## Self casts report pos (0, 0) in their events, so pos is not trusted there.
func _area_center(a: GameData.AbilityDef, ev: Dictionary, caster: int) -> Variant:
	if a.needs_point():
		return EntityViews.to_3d(ev["pos"])
	var target: int = ev.get("target", -1)
	if target >= 0 and target != caster:
		return _anchor_pos(target)
	return _anchor_pos(caster)


## Longest effect duration of the ability at `lvl`, for lingering zones.
func _ability_seconds(a: GameData.AbilityDef, lvl: int) -> float:
	var ticks := 0
	for f in a.effects:
		ticks = maxi(ticks, f.at(f.duration_ticks, f.duration_per_level_ticks, maxi(lvl, 1)))
	return ticks * TICK_SECONDS if ticks > 0 else float(table.effect(table.ability_slot(a, "area")).get("lifetime", 3.0))


func _play_slot(a: GameData.AbilityDef, slot: String, ctx: Dictionary) -> VfxEffect:
	var id := table.ability_slot(a, slot)
	return play(id, ctx) if not id.is_empty() else null


## Flies a missile effect from one entity to another; returns the flight time.
func _missile(effect_id: String, from_id: int, to_id: int, c: Color, delay: float) -> float:
	var a: Variant = _anchor_pos(from_id)
	var b: Variant = _anchor_pos(to_id)
	if a == null or b == null or effect_id.is_empty():
		return 0.0
	var from := (a as Vector3) + Vector3(0, LAUNCH_HEIGHT, 0)
	var to := (b as Vector3) + Vector3(0, LAUNCH_HEIGHT, 0)
	var flight := _flight(effect_id, from, to)
	play(effect_id, {"pos": from, "from": from, "to": to, "flight": flight, "target_id": to_id,
		"color": c, "delay": delay})
	return flight


func _missile_to_point(effect_id: String, from_id: int, to: Vector3, c: Color) -> float:
	var a: Variant = _anchor_pos(from_id)
	if a == null:
		return 0.0
	var from := (a as Vector3) + Vector3(0, LAUNCH_HEIGHT, 0)
	var flight := _flight(effect_id, from, to)
	play(effect_id, {"pos": from, "from": from, "to": to, "flight": flight, "color": c})
	return flight


func _flight(effect_id: String, from: Vector3, to: Vector3) -> float:
	var speed := float(table.effect(effect_id).get("speed", DEFAULT_MISSILE_SPEED))
	return clampf(from.distance_to(to) / maxf(speed, 0.1), 0.12, 1.2)


# --- Buffs, auras, heals ---

## Buff kinds with a visual. Other kinds (burrow, stealth, reveal...) have none.
const BUFF_KINDS := ["stun", "root", "dot", "stat_mod"]


## The buff kinds one buff_applied / buff_expired event stands for.
## world._event() merges fields without overwriting, so the sim's "type"
## field (the buff kind) is shadowed by the event type. Read "buff_type" when
## the sim provides it; otherwise infer from the ability: a stat means
## stat_mod, no stat means the ability's other kinds (keys dedupe repeats).
func _buff_kinds(ev: Dictionary, a: GameData.AbilityDef) -> Array[String]:
	var out: Array[String] = []
	var given := str(ev.get("buff_type", ""))
	if given.is_empty() and str(ev["type"]) in BUFF_KINDS:
		given = str(ev["type"])
	if not given.is_empty():
		out.append(given)
		return out
	if not str(ev.get("stat", "")).is_empty():
		out.append("stat_mod")
		return out
	if a != null:
		for f in a.effects:
			if f.type != "stat_mod" and f.type in BUFF_KINDS and not out.has(f.type):
				out.append(f.type)
	return out


func _on_buff(ev: Dictionary) -> void:
	var a := _def(ev["ability"])
	for kind in _buff_kinds(ev, a):
		_show_buff(ev, a, kind)


func _show_buff(ev: Dictionary, a: GameData.AbilityDef, type: String) -> void:
	var stat: String = ev.get("stat", "")
	var ticks: int = ev.get("ticks", 0)
	var dur := ticks * TICK_SECONDS if ticks > 0 else UNTIMED_BUFF_SECONDS
	var event_key := ""
	var c := table.ability_color(a) if a != null else table.color("arcane")
	var debuff := type == "dot"
	match type:
		"stun":
			event_key = "buff_stun"
		"root":
			event_key = "buff_root"
		"dot":
			event_key = "buff_motes"
		"stat_mod":
			debuff = _is_debuff(a, stat)
			if debuff and stat == "speed":
				event_key = "buff_slow"
			else:
				event_key = "buff_motes"
				if not debuff:
					c = table.stat_color(stat)
		_:
			return
	var ent := table.event_entry(event_key)
	if ent.has("color") and event_key != "buff_motes":
		c = table.color(str(ent["color"]))
	var key := "buff|%d|%s|%s|%s" % [ev["id"], ev["ability"], type, stat]
	var running := keyed(key)
	if running != null:
		running.lifetime = maxf(running.age, 0.0) + dur
		return
	var ctx := {"anchor": ev["id"], "duration": dur, "color": c, "key": key, "debuff": debuff,
		"radius": _body_radius(ev["id"])}
	if event_key != "buff_motes":
		ctx["offset"] = _icon_offset(ev["id"])
	play(str(ent.get("effect", "")), ctx)


## Ends the visuals of an expired buff. Without a known kind (see
## _buff_kinds) every visual of that ability on that unit ends.
func _end_buff(ev: Dictionary) -> void:
	var kind := str(ev.get("buff_type", ""))
	if kind.is_empty() and str(ev["type"]) in BUFF_KINDS:
		kind = str(ev["type"])
	var prefix := "buff|%d|%s|" % [ev["id"], ev["ability"]]
	if not kind.is_empty():
		prefix += kind + "|"
	for k: String in _keyed.keys():
		if k.begins_with(prefix):
			var n := keyed(k)
			if n != null:
				n.release()


func _is_debuff(a: GameData.AbilityDef, stat: String) -> bool:
	if a == null:
		return false
	for f in a.effects:
		if f.type == "stat_mod" and f.stat == stat:
			return f.mul_pct < 100 or f.add_milli < 0 or f.affects == "enemy"
	return false


func _on_healed(ev: Dictionary) -> void:
	if int(ev["amount"]) <= 0:
		return
	var id: int = ev["id"]
	if _clock - float(_last_sparkle.get(id, -10.0)) < HEAL_SPARKLE_GAP:
		return
	_last_sparkle[id] = _clock
	var c := table.color(str(table.event_entry("healed").get("color", "heal")))
	var a := _def(str(ev.get("ability", "")))
	if a != null and table.has_ability(a.id):
		c = table.ability_color(a)
	play(str(table.event_entry("healed").get("effect", "")), {"anchor": id, "color": c,
		"radius": _body_radius(id)})


func _heal_color(ev: Dictionary) -> Color:
	var a := _def(str(ev.get("ability", "")))
	return table.ability_color(a) if a != null else table.color("heal")


## Keeps one aura circle per (hero, learned aura); drops the rest.
func _scan_auras() -> void:
	if world == null:
		return
	_aura_seen.clear()
	for e in world.entities():
		if not e.alive or not e.is_unit() or e.ability_state == null or e.hidden:
			continue
		for aid in world.abilities.abilities_of(e):
			var a := _def(aid)
			if a == null or not a.is_aura() or world.abilities.level_of(e, aid) <= 0:
				continue
			var key := "aura|%d|%s" % [e.id, aid]
			_aura_seen[key] = true
			if keyed(key) == null:
				var r := Fixed.to_float(a.radius)
				_play_slot(a, "aura", {"anchor": e.id, "duration": INF, "key": key,
					"radius": r if r > 0.0 else Fixed.to_float(e.radius) * 1.8, "color": table.ability_color(a)})
	for k: String in _keyed.keys():
		if k.begins_with("aura|") and not _aura_seen.has(k):
			var n := keyed(k)
			if n != null:
				n.release()


# --- Combat projectiles and deaths ---

func _on_projectile_spawned(ev: Dictionary) -> void:
	var style := table.projectile_style(str(ev.get("attacker_type", "")), str(ev.get("damage_type", "")))
	var h := AIR_HEIGHT if bool(ev.get("target_air", false)) else LAUNCH_HEIGHT
	var from := EntityViews.to_3d(ev["pos"]) + Vector3(0, LAUNCH_HEIGHT, 0)
	var fx := play(str(style.get("trail", "")), {"pos": from, "from": from, "height": h,
		"color": table.color(str(style.get("color", "arcane")))})
	_trails[ev["projectile"]] = {"fx": fx, "style": style, "serial": fx.serial if fx != null else -1, "height": h}


func _on_projectile_impact(ev: Dictionary) -> void:
	var rec: Dictionary = _trails.get(ev["projectile"], {})
	_trails.erase(ev["projectile"])
	var h: float = rec.get("height", LAUNCH_HEIGHT)
	var at := EntityViews.to_3d(ev["pos"]) + Vector3(0, h, 0)
	var fx: VfxEffect = rec.get("fx")
	if fx != null and fx.active and fx.serial == int(rec["serial"]) and fx.has_method("land"):
		fx.call("land", at)
	if bool(ev.get("expired", false)):
		_play_event("projectile_fizzle", {"pos": at})
		return
	var style: Dictionary = rec.get("style", table.projectile_style("", ""))
	play(str(style.get("impact", "")), {"pos": at, "radius": 0.6,
		"color": table.color(str(style.get("color", "arcane")))})


## Moves every tracked trail head to its projectile's new sim position.
func _update_trails() -> void:
	if world == null or _trails.is_empty():
		return
	for p in world.projectiles():
		var rec: Dictionary = _trails.get(p.id, {})
		if rec.is_empty():
			continue
		var fx: VfxEffect = rec["fx"]
		if fx != null and fx.active and fx.serial == int(rec["serial"]) and fx.has_method("push"):
			fx.call("push", EntityViews.to_3d(p.position) + Vector3(0, float(rec["height"]), 0), TICK_SECONDS)


func _on_died(ev: Dictionary) -> void:
	var at: Variant = views.interpolated_position(ev["id"]) if views != null else null
	var pos: Vector3 = at if at != null else EntityViews.to_3d(ev["pos"])
	if int(ev["kind"]) == Entity.Kind.BUILDING:
		_play_event("died_building", {"pos": pos})
		return
	if int(ev["kind"]) != Entity.Kind.UNIT:
		return
	var r := 0.5
	if world != null and world.data.units.has(ev["type_id"]):
		r = Fixed.to_float((world.data.units[ev["type_id"]] as GameData.UnitDef).radius)
	play(str(table.event_entry("died").get("effect", "")), {"pos": pos, "radius": maxf(r, 0.3),
		"color": table.ichor_color(str(ev["type_id"]))})


func _play_event(type: String, ctx: Dictionary) -> VfxEffect:
	var ent := table.event_entry(type)
	if ent.is_empty():
		return null
	if not ctx.has("color"):
		ctx["color"] = table.color(str(ent.get("color", "arcane")))
	if ent.has("radius"):
		ctx["radius"] = float(ent["radius"])
	elif ctx.has("anchor") and not ctx.has("radius"):
		ctx["radius"] = _body_radius(int(ctx["anchor"]))
	return play(str(ent.get("effect", "")), ctx)


func _event_effect(type: String) -> String:
	return str(table.event_entry(type).get("effect", ""))


# --- Helpers ---

## Calls `method` on the entity's model if it implements it (see docs/VFX.md;
## play_cast(ability, phase) itself is driven by combat_fx.gd). Flyers are
## wrapped (ground root + lifted model), so look one level in.
func _model_call(id: int, method: String, kind: String) -> void:
	if views == null:
		return
	var model: Node = views.model_of(id)
	if model != null and not model.has_method(method) and model.get_child_count() > 0:
		model = model.get_child(0)
	if model == null or not model.has_method(method):
		return
	if method == "play_cast":
		model.call(method, kind)
	else:
		model.call(method)


func _def(ability_id: String) -> GameData.AbilityDef:
	if world == null or ability_id.is_empty():
		return null
	return world.data.abilities.get(ability_id)


func _anchor_pos(id: int) -> Variant:
	if id < 0:
		return null
	if world != null and world.get_entity(id) == null:
		return null
	if views != null:
		var at: Variant = views.interpolated_position(id)
		if at != null:
			return at
	var e := world.get_entity(id) if world != null else null
	return EntityViews.to_3d(e.position) if e != null else null


func _icon_offset(id: int) -> Vector3:
	if views != null:
		var top: Variant = views.bar_anchor(id)
		var at: Variant = views.interpolated_position(id)
		if top != null and at != null:
			return (top as Vector3) - (at as Vector3) + Vector3(0, 0.45, 0)
	return Vector3(0, ICON_HEIGHT, 0)


func _body_radius(id: int) -> float:
	var e := world.get_entity(id) if world != null else null
	return maxf(Fixed.to_float(e.radius), 0.35) if e != null else 0.5


## False when fog hides the effect's unit or point from the local player.
func _fog_allows(ctx: Dictionary) -> bool:
	var anchor := int(ctx.get("anchor", -1))
	if anchor >= 0:
		if not shows.is_valid() or world == null:
			return true
		var e := world.get_entity(anchor)
		return e == null or bool(shows.call(e))
	if not point_shown.is_valid():
		return true
	var p: Vector3 = ctx["pos"]
	return bool(point_shown.call(Vector2i(Fixed.from_float(p.x), Fixed.from_float(p.z))))


func _too_far(pos: Vector3, prio: int) -> bool:
	var cull := float(_tier_cfg.get("cull_distance", 0.0))
	if camera == null or cull <= 0.0 or not camera.is_inside_tree():
		return false
	return camera.global_position.distance_to(pos) > cull * _reach(prio)


## Hero moments (priority 3) are visible a bit farther out.
static func _reach(prio: int) -> float:
	return 1.5 if prio >= 3 else 1.0


## The oldest running effect with the lowest priority not above `prio`.
func _cheapest(prio: int) -> VfxEffect:
	var best: VfxEffect = null
	for n in _active:
		if n.priority > prio:
			continue
		if best == null or n.priority < best.priority or (n.priority == best.priority and n.serial < best.serial):
			best = n
	return best


func _retire(n: VfxEffect) -> void:
	if _keyed.get(n.key) == n:
		_keyed.erase(n.key)
	n.stop()
	_active.erase(n)


func _pool(effect_id: String) -> VfxPool:
	var p: VfxPool = _pools.get(effect_id)
	if p == null:
		var script: GDScript = load(table.script_path(effect_id))
		p = VfxPool.new(effect_id, table.effect(effect_id), script, self, _tier_cfg, tier)
		_pools[effect_id] = p
	return p
