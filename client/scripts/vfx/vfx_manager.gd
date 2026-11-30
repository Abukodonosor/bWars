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
@warning_ignore("unused_signal")  # emitted by parts/vfx_abilities.gd
signal cast_animation(entity_id: int, kind: String)

# Effect kinds live in scripts/vfx/parts/: event dispatch, spells, buffs and
# heals, combat, and the shared helpers; this node keeps the pool and loop.
const VfxEvents = preload("parts/vfx_events.gd")
const VfxAbilities = preload("parts/vfx_abilities.gd")
const VfxBuffs = preload("parts/vfx_buffs.gd")
const VfxCombat = preload("parts/vfx_combat.gd")
const VfxHelpers = preload("parts/vfx_helpers.gd")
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


## The parts in scripts/vfx/parts/ (each holds this manager as vm).
var vfx_events := VfxEvents.new(self)
var vfx_abilities := VfxAbilities.new(self)
var vfx_buffs := VfxBuffs.new(self)
var vfx_combat := VfxCombat.new(self)
var vfx_helpers := VfxHelpers.new(self)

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


# --- Abilities ---

# --- Buffs, auras, heals ---

## Buff kinds with a visual. Other kinds (burrow, stealth, reveal...) have none.
const BUFF_KINDS := ["stun", "root", "dot", "stat_mod"]


# --- Combat projectiles and deaths ---

# --- Helpers ---


# --- Moved to scripts/vfx/parts/ (entry points other code calls) ---

func _anchor_pos(id: int) -> Variant: return vfx_helpers._anchor_pos(id)

func _buff_kinds(ev: Dictionary, a: GameData.AbilityDef) -> Array[String]: return vfx_buffs._buff_kinds(ev, a)

func _cheapest(prio: int) -> VfxEffect: return vfx_helpers._cheapest(prio)

func _fog_allows(ctx: Dictionary) -> bool: return vfx_helpers._fog_allows(ctx)

func _pool(effect_id: String) -> VfxPool: return vfx_helpers._pool(effect_id)

static func _reach(prio: int) -> float: return VfxHelpers._reach(prio)

func _retire(n: VfxEffect) -> void: vfx_helpers._retire(n)

func _too_far(pos: Vector3, prio: int) -> bool: return vfx_helpers._too_far(pos, prio)

func on_events(events: Array[Dictionary]) -> void: vfx_events.on_events(events)
