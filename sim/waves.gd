## Mode waves (survival, gauntlet): groups of enemy units that spawn on a
## timer at the opponent's start and attack-move to the defender's start.
## Each wave is growth_percent bigger than the last (compounding).
##
## Driven by World.rules (waves block) and configured once at match setup
## (configure), owned by the opponent slot. Not the raid director: raids and
## roaming threats belong to the neutrals system and read rules.pressure
## (docs/MODES.md). Deterministic: spawns happen at fixed ticks in a fixed
## order and the state is hashed.
extends RefCounted

const Fixed = preload("fixed.gd")
const Command = preload("command.gd")
const StateHash = preload("state_hash.gd")

## Hard cap on one wave, whatever the growth.
const MAX_WAVE_SIZE := 60
## Gap between units of a wave (world units).
const SPACING := 1.5

## Weak: the World owns this object (see combat.gd).
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef

var enabled := false
## Player slot the waves belong to (-1 = none).
var owner := -1
## Fixed-point spawn point and attack-move goal.
var spawn := Vector2i.ZERO
var target := Vector2i.ZERO
## Unit ids sent, cycled.
var units: Array[String] = []
## Tick of the next wave, and waves sent so far.
var next_tick := 0
var sent := 0
var interval_ticks := 1
var first_count := 1
var growth_pct := 0
var max_waves := 0


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## Turns waves on for `wave_owner` with the World's rules. `unit_ids` empty
## or unknown ids are dropped; with nothing left waves stay off.
func configure(wave_owner: int, from: Vector2i, to: Vector2i, unit_ids: Array[String]) -> void:
	var r = world.rules
	units = []
	for id in unit_ids:
		if world.data.units.has(id):
			units.append(id)
	enabled = r.waves_enabled and wave_owner >= 0 and not units.is_empty()
	owner = wave_owner
	spawn = from
	target = to
	interval_ticks = maxi(1, roundi(r.wave_interval_seconds * Fixed.TICK_RATE))
	next_tick = roundi(r.wave_first_seconds * Fixed.TICK_RATE)
	first_count = r.wave_count
	growth_pct = r.wave_growth_pct
	max_waves = r.wave_max
	sent = 0


## Units in wave number `n` (0-based). Growth compounds on thousandths so
## small waves still grow (4, 4, 5, 6, 8, ... at 20%).
func size_of(n: int) -> int:
	var milli := first_count * 1000
	for i in n:
		milli = milli * (100 + growth_pct) / 100
		if milli >= MAX_WAVE_SIZE * 1000:
			return MAX_WAVE_SIZE
	return mini(milli / 1000, MAX_WAVE_SIZE)


func finished() -> bool:
	return max_waves > 0 and sent >= max_waves


## Game seconds until the next wave (-1 when none is coming). HUD only.
func seconds_to_next() -> float:
	if not enabled or finished():
		return -1.0
	return maxf(0.0, float(next_tick - world.tick) / Fixed.TICK_RATE)


func tick() -> void:
	if not enabled or finished() or world.tick < next_tick:
		return
	var n := size_of(sent)
	var dir := target - spawn
	var len := maxi(1, Fixed.dist(spawn, target))
	# Rows across the line of advance, a few units wide.
	var side := Vector2i(-dir.y * Fixed.SCALE / len, dir.x * Fixed.SCALE / len)
	var back := Vector2i(-dir.x * Fixed.SCALE / len, -dir.y * Fixed.SCALE / len)
	var step := Fixed.from_float(SPACING)
	var ids: Array[int] = []
	for i in n:
		var type_id: String = units[(sent + i) % units.size()]
		var col := i % 5 - 2
		var row := i / 5
		var p := spawn + side * col * step / Fixed.SCALE + back * row * step / Fixed.SCALE
		var e = world.spawn_unit(type_id, owner, world.free_spot_for(type_id, p))
		ids.append(e.id)
	world.issue(Command.attack_move(world.tick + 1, owner, ids, target))
	world._event("wave_spawned", {"wave": sent + 1, "count": n, "owner": owner})
	sent += 1
	next_tick += interval_ticks


func hash_into(h: StateHash) -> void:
	h.add_int(1 if enabled else 0)
	h.add_int(owner)
	h.add_int(next_tick)
	h.add_int(sent)
	h.add_vec(spawn)
	h.add_vec(target)
	for id in units:
		h.add_str(id)
