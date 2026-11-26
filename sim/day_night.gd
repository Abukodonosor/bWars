## The world clock: day, dusk, night, dawn, and the per-phase stat bias of
## diurnal and nocturnal bugs. Owned by the World (see combat.gd for why the
## back-reference is weak).
##
## Time is an integer tick counter into the cycle, advanced once per step
## unless frozen, so the clock is part of the deterministic state. Cycle:
##   [0, day - twilight)            day
##   [day - twilight, day)          dusk
##   [day, day + night - twilight)  night
##   [day + night - twilight, end)  dawn
## Phase changes emit dusk_begins / night_begins / dawn_begins / day_begins.
## Settings come from data/rules/rules.json, overridden per map; with no
## rules the clock is off and it is always day.
extends RefCounted

const Fixed = preload("fixed.gd")
const StateHash = preload("state_hash.gd")

enum Phase { DAY, DUSK, NIGHT, DAWN }
const PHASE_NAMES: Array[String] = ["day", "dusk", "night", "dawn"]
const PHASE_EVENTS: Array[String] = ["day_begins", "dusk_begins", "night_begins", "dawn_begins"]
## Seconds; used for fields a rules file or map leaves out.
const DEFAULTS := {"enabled": true, "day_seconds": 300.0, "night_seconds": 180.0,
	"twilight_seconds": 30.0, "start_seconds": 60.0, "frozen": false}

var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef

var enabled := false
var frozen := false
var day_ticks: int = 1
var night_ticks: int = 1
var twilight_ticks: int = 0
## Ticks into the current cycle.
var time: int = 0
var phase: Phase = Phase.DAY


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## Applies settings (seconds, see DEFAULTS); `settings` empty = clock off.
## Sets the time to start_seconds without phase events (match setup).
func configure(settings: Dictionary) -> void:
	if settings.is_empty():
		enabled = false
		frozen = false
		time = 0
		phase = Phase.DAY
		return
	var s := DEFAULTS.duplicate()
	s.merge(settings, true)
	enabled = bool(s["enabled"])
	frozen = bool(s["frozen"])
	day_ticks = maxi(2, Fixed.seconds_to_ticks(float(s["day_seconds"])))
	night_ticks = maxi(2, Fixed.seconds_to_ticks(float(s["night_seconds"])))
	# Twilight always leaves at least one tick of full day and full night.
	twilight_ticks = clampi(roundi(float(s["twilight_seconds"]) * Fixed.TICK_RATE), 0, mini(day_ticks, night_ticks) - 1)
	time = posmod(roundi(float(s["start_seconds"]) * Fixed.TICK_RATE), cycle_ticks())
	phase = phase_at(time) if enabled else Phase.DAY


func cycle_ticks() -> int:
	return day_ticks + night_ticks


func phase_at(t: int) -> Phase:
	if t < day_ticks - twilight_ticks:
		return Phase.DAY
	if t < day_ticks:
		return Phase.DUSK
	if t < day_ticks + night_ticks - twilight_ticks:
		return Phase.NIGHT
	return Phase.DAWN


## One tick. Returns true when the phase changed (the World then refreshes
## phase-dependent state).
func advance() -> bool:
	if not enabled or frozen:
		return false
	time = (time + 1) % cycle_ticks()
	var p := phase_at(time)
	if p == phase:
		return false
	phase = p
	world._event(PHASE_EVENTS[p], {"phase": PHASE_NAMES[p], "time": time})
	return true


func phase_name() -> String:
	return PHASE_NAMES[phase]


## True during the night half's full-dark part (not dusk or dawn).
func is_night() -> bool:
	return phase == Phase.NIGHT


## 0..1 through the whole cycle, 0 = sunrise. For display only.
func progress() -> float:
	return float(time) / cycle_ticks() if enabled else 0.0


## 0..1 through the current phase. For display only (e.g. sky blending).
func phase_progress() -> float:
	if not enabled:
		return 0.0
	var start := 0
	var length := day_ticks - twilight_ticks
	match phase:
		Phase.DUSK:
			start = day_ticks - twilight_ticks
			length = twilight_ticks
		Phase.NIGHT:
			start = day_ticks
			length = night_ticks - twilight_ticks
		Phase.DAWN:
			start = day_ticks + night_ticks - twilight_ticks
			length = twilight_ticks
	return float(time - start) / maxi(1, length)


## HUD icon per phase.
const PHASE_ICONS: Array[String] = ["sun", "sunset", "moon", "sunrise"]


## 0..1 light level for rendering: 1 by day, 0 at night, a linear ramp down
## through dusk and up through dawn. Display only (float, never sim state).
func daylight() -> float:
	if not enabled:
		return 1.0
	match phase:
		Phase.DAY:
			return 1.0
		Phase.NIGHT:
			return 0.0
		Phase.DUSK:
			return 1.0 - phase_progress()
	return phase_progress()


## Everything a HUD clock or the lighting needs, in one read per frame.
func indicator() -> Dictionary:
	var next := ticks_to_next_phase()
	return {
		"enabled": enabled,
		"frozen": frozen,
		"phase": phase_name(),
		"icon": PHASE_ICONS[phase],
		"is_night": phase == Phase.NIGHT,
		"progress": progress(),
		"phase_progress": phase_progress(),
		"daylight": daylight(),
		"seconds_to_next_phase": float(next) / Fixed.TICK_RATE if next >= 0 else -1.0,
		"next_phase": PHASE_NAMES[(phase + 1) % 4] if enabled else "day",
	}


## Ticks until the next phase change, or -1 when the clock is stopped.
func ticks_to_next_phase() -> int:
	if not enabled or frozen:
		return -1
	var t := time
	var n := 0
	while phase_at(t) == phase:
		t = (t + 1) % cycle_ticks()
		n += 1
	return n


# --- Circadian effects ---

## Percent delta for `stat` ("damage", "armor", "speed", "regen") of `e` in
## the current phase: the day value by day, the night value by night, their
## midpoint at dusk and dawn. 0 for buildings, units without a circadian
## block, and when the clock is off.
func stat_pct(e, stat: String) -> int:
	if not enabled or not e.is_unit():
		return 0
	var ud = world.data.units.get(e.type_id)
	if ud == null or ud.circadian.is_empty():
		return 0
	var d: int = (ud.circadian.get("day", {}) as Dictionary).get(stat, 0)
	var n: int = (ud.circadian.get("night", {}) as Dictionary).get(stat, 0)
	match phase:
		Phase.DAY:
			return d
		Phase.NIGHT:
			return n
	# Truncates toward zero, the same on every machine.
	return (d + n) / 2


## `value` scaled by a percent delta (integer, truncating).
static func scaled(value: int, pct: int) -> int:
	return value * (100 + pct) / 100


## Sight radius (fixed-point) of `e` now: its phase vision if data sets one,
## else its normal sight. Twilight is the midpoint of day and night.
func vision(e) -> int:
	var ad = world.data.attack_def(e.type_id)
	var base: int = ad.acquire_range if ad != null else 0
	if not enabled or not e.is_unit():
		return base
	var ud = world.data.units.get(e.type_id)
	var d: int = ud.vision_day if ud.vision_day >= 0 else base
	var n: int = ud.vision_night if ud.vision_night >= 0 else base
	match phase:
		Phase.DAY:
			return d
		Phase.NIGHT:
			return n
	return (d + n) / 2


## Whether a neutral creep should be asleep in the current phase.
func should_sleep(e) -> bool:
	if not enabled or not e.is_unit() or e.owner >= 0:
		return false
	var ud = world.data.units.get(e.type_id)
	return ud != null and ud.sleeps_at != "" and ud.sleeps_at == phase_name()


# --- Save / load ---

## Everything the clock needs to continue exactly (ticks, not seconds).
func to_dict() -> Dictionary:
	return {"enabled": enabled, "frozen": frozen, "day_ticks": day_ticks, "night_ticks": night_ticks,
		"twilight_ticks": twilight_ticks, "time": time}


func from_dict(d: Dictionary) -> void:
	enabled = bool(d.get("enabled", false))
	frozen = bool(d.get("frozen", false))
	day_ticks = maxi(2, int(d.get("day_ticks", 2)))
	night_ticks = maxi(2, int(d.get("night_ticks", 2)))
	twilight_ticks = clampi(int(d.get("twilight_ticks", 0)), 0, mini(day_ticks, night_ticks) - 1)
	time = posmod(int(d.get("time", 0)), cycle_ticks())
	phase = phase_at(time) if enabled else Phase.DAY


func hash_into(h: StateHash) -> void:
	h.add_int(1 if enabled else 0)
	h.add_int(1 if frozen else 0)
	h.add_int(day_ticks)
	h.add_int(night_ticks)
	h.add_int(twilight_ticks)
	h.add_int(time)
	h.add_int(phase)
