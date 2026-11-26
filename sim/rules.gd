## Match rules: the ruleset of the picked game mode (data/modes/*.json) plus
## the player's Customize overrides, fixed for the whole match.
##
## Set on the World at creation (World.set_rules) and part of the state hash,
## so a replay or a lockstep peer with other rules desyncs at once instead of
## drifting. Every system reads its switches here instead of hardcoding them;
## the defaults are exactly how the sim played before modes existed, so a
## plain World.new() (tests, the editor) is unchanged. docs/MODES.md lists
## every rule and which system reads it.
##
## The canonical form is the nested "rules" block of a mode file (to_dict /
## from_dict); the typed fields below are the same values, ready for the sim.
extends RefCounted

const Fixed = preload("fixed.gd")
const StateHash = preload("state_hash.gd")

const FOG_MODES: Array[String] = ["normal", "explored", "off"]
const PRESSURE_LEVELS: Array[String] = ["off", "low", "normal", "high", "brutal"]
const AI_LEVELS: Array[String] = ["easy", "normal", "hard", "brutal"]
const SPEEDS: Array[String] = ["slow", "normal", "fast", "faster"]
const WIN_KINDS: Array[String] = ["destroy_all_buildings", "destroy_main_base", "kill_hero", "eliminate_all",
	"survive", "kill_units", "hold_points"]
## Kinds that knock a player out (the last one standing wins); the others win outright.
const ELIMINATION_KINDS: Array[String] = ["destroy_all_buildings", "destroy_main_base", "kill_hero", "eliminate_all"]

## The canonical rules block with every field. A mode file states only what
## it changes; from_dict deep-merges it over this.
const DEFAULTS := {
	"economy": {"enabled": true, "start_resources": {}, "start_workers": -1, "gather_rate_percent": 100,
		"income_cap": 0, "start_buildings": true},
	"supply_cap": 100,
	"fog": "normal",
	"day_night": {"enabled": true, "cycle_seconds": 0},
	"raids": {"pressure": "normal"},
	"neutrals": {"density_percent": 100},
	"heroes": {"allowed": true, "max_level": 10, "start_level": 1, "max_heroes": 0, "start_with_hero": false},
	"evolution": {"xp_gating": false, "super_forms": true, "elements": true},
	"loot": true,
	"game_speed": "faster",
	"win_conditions": [{"kind": "destroy_all_buildings"}],
	"time_limit_minutes": 0,
	"factions": {"allowed": [], "species": []},
	"maps": {"ids": [], "min_players": 1, "max_players": 16},
	"ai": {"enabled": true, "difficulty": "normal"},
	"army": {"budget": 0, "units": []},
	"waves": {"enabled": false, "first_seconds": 60, "interval_seconds": 45, "count": 4, "growth_percent": 20,
		"max_waves": 0, "units": []},
	"sandbox": false,
}

## Mode identity ("" = no mode: tests and the editor).
var mode_id := ""
var mode_name := ""

var economy_enabled := true
## Replaces the faction's start resources when not empty.
var start_resources: Dictionary = {}
## Replaces the faction's start worker count when >= 0.
var start_workers := -1
var gather_rate_pct := 100
## Most of each resource a player may hold (0 = no cap).
var income_cap := 0
var start_buildings := true
var supply_cap := 100
# Stage 1 (user decision): the simple classic game. Fog, day/night, raids and loot are
# off unless a mode turns them on; docs/ROADMAP.md lists when they come back.
var fog := "off"
var day_night := false
## 0 = the data's cycle length.
var day_night_cycle_seconds := 0.0
var pressure := "off"
var neutral_density_pct := 100
var heroes_allowed := true
var hero_max_level := 10
var hero_start_level := 1
## 0 = the faction's max_heroes.
var max_heroes := 0
var start_with_hero := false
var evo_xp_gating := false
var evo_super_forms := true
var evo_elements := true
var loot := false
var game_speed := "faster"
var win_conditions: Array[Dictionary] = []
var time_limit_minutes := 0.0
var allowed_factions: Array[String] = []
var allowed_species: Array[String] = []
var map_ids: Array[String] = []
var map_min_players := 1
var map_max_players := 16
var ai_enabled := true
var ai_difficulty := "normal"
var army_budget := 0
## [{id, count}] given to every player at the start.
var army_units: Array[Dictionary] = []
var waves_enabled := false
var wave_first_seconds := 60.0
var wave_interval_seconds := 45.0
var wave_count := 4
var wave_growth_pct := 20
var wave_max := 0
var wave_units: Array[String] = []
var sandbox := false
## The match's mod set (sim/mods.gd): load order and its hash. Stored with the
## rules so replays and lockstep peers can refuse a different mod set.
var mods: Array[String] = []
var mods_hash := ""

var _dict: Dictionary = {}


func _init() -> void:
	_set_from(DEFAULTS.duplicate(true))


# --- Building rules ---

## Rules of a mode file ({id, name, rules, ...}) with optional overrides
## (a partial rules block, e.g. from the Customize panel).
static func from_mode(mode: Dictionary, overrides: Dictionary = {}):
	var r = from_dict(mode.get("rules", {}) if mode.get("rules") is Dictionary else {})
	r.mode_id = str(mode.get("id", ""))
	r.mode_name = str(mode.get("name", r.mode_id))
	if not overrides.is_empty():
		r.apply_overrides(overrides)
	return r


## Rules from a (partial) rules block; missing fields keep DEFAULTS.
static func from_dict(block: Dictionary):
	var r = new()
	r._set_from(merge(DEFAULTS, block))
	return r


## A copy with `patch` (a partial rules block) merged over these rules.
func apply_overrides(patch: Dictionary) -> void:
	_set_from(merge(_dict, patch))


## Deep merge: objects merge key by key, everything else (arrays included) is
## replaced. Same rule as mod overlays (sim/mods.gd).
static func merge(base: Dictionary, patch: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k: Variant in patch:
		var v: Variant = patch[k]
		if out.get(k) is Dictionary and v is Dictionary:
			out[k] = merge(out[k], v)
		else:
			out[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
	return out


## Canonical rules block (every field), for match files and replays.
func to_dict() -> Dictionary:
	return _dict.duplicate(true)


## Only the fields where `other` differs from these rules (the Customize diff).
func diff_from(other) -> Dictionary:
	return _diff(other.to_dict(), _dict)


static func _diff(base: Dictionary, now: Dictionary) -> Dictionary:
	var out := {}
	for k: Variant in now:
		if base.get(k) is Dictionary and now[k] is Dictionary:
			var sub := _diff(base[k], now[k])
			if not sub.is_empty():
				out[k] = sub
		elif not base.has(k) or not _same(base[k], now[k]):
			out[k] = now[k]
	return out


## Equal values; JSON numbers are floats and UI numbers ints, so 5 == 5.0.
static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	return JSON.stringify(a, "", true) == JSON.stringify(b, "", true)


func _set_from(d: Dictionary) -> void:
	_dict = d
	var eco: Dictionary = _obj(d, "economy")
	economy_enabled = bool(eco.get("enabled", true))
	start_resources = {}
	var sr: Variant = eco.get("start_resources", {})
	if sr is Dictionary:
		for k: String in sr:
			start_resources[k] = maxi(0, int(sr[k]))
	start_workers = clampi(int(eco.get("start_workers", -1)), -1, 50)
	gather_rate_pct = clampi(int(eco.get("gather_rate_percent", 100)), 0, 500)
	income_cap = maxi(0, int(eco.get("income_cap", 0)))
	start_buildings = bool(eco.get("start_buildings", true))
	supply_cap = clampi(int(d.get("supply_cap", 100)), 1, 400)
	fog = _pick(str(d.get("fog", "off")), FOG_MODES, "off")
	var dn: Dictionary = _obj(d, "day_night")
	day_night = bool(dn.get("enabled", false))
	day_night_cycle_seconds = maxf(0.0, float(dn.get("cycle_seconds", 0)))
	pressure = _pick(str(_obj(d, "raids").get("pressure", "off")), PRESSURE_LEVELS, "off")
	neutral_density_pct = clampi(int(_obj(d, "neutrals").get("density_percent", 100)), 0, 200)
	var h: Dictionary = _obj(d, "heroes")
	heroes_allowed = bool(h.get("allowed", true))
	hero_max_level = clampi(int(h.get("max_level", 10)), 1, 10)
	hero_start_level = clampi(int(h.get("start_level", 1)), 1, hero_max_level)
	max_heroes = clampi(int(h.get("max_heroes", 0)), 0, 5)
	start_with_hero = bool(h.get("start_with_hero", false)) and heroes_allowed
	var evo: Dictionary = _obj(d, "evolution")
	evo_xp_gating = bool(evo.get("xp_gating", false))
	evo_super_forms = bool(evo.get("super_forms", true))
	evo_elements = bool(evo.get("elements", true))
	loot = bool(d.get("loot", false))
	game_speed = _pick(str(d.get("game_speed", "faster")), SPEEDS, "faster")
	win_conditions = []
	var wc: Variant = d.get("win_conditions", [])
	if wc is Array:
		for c: Variant in wc:
			if c is Dictionary and WIN_KINDS.has(str(c.get("kind", ""))):
				win_conditions.append(c.duplicate(true))
	if win_conditions.is_empty():
		win_conditions.append({"kind": "destroy_all_buildings"})
	time_limit_minutes = clampf(float(d.get("time_limit_minutes", 0)), 0.0, 240.0)
	var fa: Dictionary = _obj(d, "factions")
	allowed_factions = _ids(fa.get("allowed", []))
	allowed_species = _ids(fa.get("species", []))
	var mp: Dictionary = _obj(d, "maps")
	map_ids = _ids(mp.get("ids", []))
	map_min_players = clampi(int(mp.get("min_players", 1)), 1, 16)
	map_max_players = clampi(int(mp.get("max_players", 16)), 1, 16)
	var ai: Dictionary = _obj(d, "ai")
	ai_enabled = bool(ai.get("enabled", true))
	ai_difficulty = _pick(str(ai.get("difficulty", "normal")), AI_LEVELS, "normal")
	var army: Dictionary = _obj(d, "army")
	army_budget = maxi(0, int(army.get("budget", 0)))
	army_units = []
	var au: Variant = army.get("units", [])
	if au is Array:
		for e: Variant in au:
			if e is Dictionary and e.has("id"):
				army_units.append({"id": str(e["id"]), "count": clampi(int(e.get("count", 1)), 1, 50)})
	var w: Dictionary = _obj(d, "waves")
	waves_enabled = bool(w.get("enabled", false))
	wave_first_seconds = maxf(0.0, float(w.get("first_seconds", 60)))
	wave_interval_seconds = maxf(5.0, float(w.get("interval_seconds", 45)))
	wave_count = clampi(int(w.get("count", 4)), 1, 50)
	wave_growth_pct = clampi(int(w.get("growth_percent", 20)), 0, 300)
	wave_max = maxi(0, int(w.get("max_waves", 0)))
	wave_units = _ids(w.get("units", []))
	sandbox = bool(d.get("sandbox", false))


static func _obj(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	return v if v is Dictionary else {}


static func _ids(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x: Variant in v:
			out.append(str(x))
	return out


static func _pick(v: String, allowed: Array[String], fallback: String) -> String:
	return v if allowed.has(v) else fallback


# --- What the sim reads ---

## Resource taken per worker trip: the unit's amount scaled by the gather
## rate, at least 1 while gathering is on, 0 when the economy is off.
func gather_amount(base: int) -> int:
	if not economy_enabled or gather_rate_pct <= 0 or base <= 0:
		return 0
	return maxi(1, base * gather_rate_pct / 100)


## How much of `gain` a player holding `current` may keep under income_cap.
func capped_gain(current: int, gain: int) -> int:
	if income_cap <= 0 or gain <= 0:
		return gain
	return clampi(income_cap - current, 0, gain)


## 0 (off) .. 4 (brutal): what the raid director scales by.
func pressure_level() -> int:
	return PRESSURE_LEVELS.find(pressure)


func raids_enabled() -> bool:
	return pressure != "off"


func time_limit_ticks() -> int:
	return roundi(time_limit_minutes * 60.0 * Fixed.TICK_RATE)


func has_win(kind: String) -> bool:
	return win_conditions.any(func(c: Dictionary) -> bool: return c["kind"] == kind)


func win(kind: String) -> Dictionary:
	for c in win_conditions:
		if c["kind"] == kind:
			return c
	return {}


## Day/night clock settings for World.configure_day_night (feat/day-night):
## `base` is the data's settings (seconds); the cycle is rescaled keeping the
## day/night ratio and twilight share. Off -> {"enabled": false}.
func day_night_settings(base: Dictionary) -> Dictionary:
	if not day_night:
		return {"enabled": false}
	var out := base.duplicate()
	out["enabled"] = true
	if day_night_cycle_seconds > 0.0:
		var day := float(base.get("day_seconds", 300.0))
		var night := float(base.get("night_seconds", 180.0))
		var scale := day_night_cycle_seconds / maxf(1.0, day + night)
		out["day_seconds"] = day * scale
		out["night_seconds"] = night * scale
		out["twilight_seconds"] = float(base.get("twilight_seconds", 30.0)) * scale
		out["start_seconds"] = float(base.get("start_seconds", 60.0)) * scale
	return out


## Fog settings for the vision system (feat/fog-of-war's Vision.configure).
func fog_settings() -> Dictionary:
	return {"mode": fog}


## A faction "start" block ({resources, buildings, units}) with this mode's
## economy applied: resources replaced, the worker line resized, buildings
## dropped when start_buildings is off.
func start_block(start: Dictionary, worker_id: String) -> Dictionary:
	var out := start.duplicate(true)
	if not start_resources.is_empty():
		out["resources"] = start_resources.duplicate()
	if not start_buildings:
		out["buildings"] = []
	if start_workers >= 0:
		var units: Array = []
		var placed := false
		for entry: Dictionary in out.get("units", []):
			if str(entry.get("id", "")) == worker_id:
				if not placed and start_workers > 0:
					units.append({"id": worker_id, "count": start_workers})
				placed = true
			else:
				units.append(entry)
		if not placed and start_workers > 0 and not worker_id.is_empty():
			units.push_front({"id": worker_id, "count": start_workers})
		out["units"] = units
	return out


## Copies of the i-th neutral map unit (in file order) to spawn: spreads
## density_percent evenly over the list (0, 1 or 2 copies each).
func neutral_copies(i: int) -> int:
	return (i + 1) * neutral_density_pct / 100 - i * neutral_density_pct / 100


func faction_allowed(faction_id: String) -> bool:
	return allowed_factions.is_empty() or allowed_factions.has(faction_id)


## A side pick: a faction id, or a species id whose faction is `faction_id`.
func side_allowed(side_id: String, faction_id: String, is_species: bool) -> bool:
	if not faction_allowed(faction_id):
		return false
	if is_species and not allowed_species.is_empty():
		return allowed_species.has(side_id)
	return true


## Whether a map file ({id, players, ...}) can host this mode.
func map_allowed(map: Dictionary) -> bool:
	if not map_ids.is_empty() and not map_ids.has(str(map.get("id", ""))):
		return false
	var players := int(map.get("players", 2))
	return players >= map_min_players and players <= map_max_players


# --- Text for the start screen, HUD and F12 help ---

## One line per win condition, e.g. "Survive 15 minutes".
func win_lines() -> Array[String]:
	var out: Array[String] = []
	for c in win_conditions:
		out.append(win_text(c))
	if time_limit_minutes > 0.0:
		out.append("Time limit %s: most kills wins" % _minutes(time_limit_minutes))
	return out


static func win_text(c: Dictionary) -> String:
	match str(c.get("kind", "")):
		"destroy_all_buildings":
			return "Destroy every enemy building"
		"destroy_main_base":
			return "Destroy the enemy main base"
		"kill_hero":
			return "Kill the enemy hero"
		"eliminate_all":
			return "Wipe out every enemy unit and building"
		"survive":
			return "Survive %s" % _minutes(float(c.get("minutes", 0)))
		"kill_units":
			return "Kill %d enemy units" % int(c.get("count", 0))
		"hold_points":
			var n := (c.get("points", [{}]) as Array).size()
			return "Hold %d of %d control point%s for %d s" % [int(c.get("count", n)), n, "s" if n != 1 else "",
				int(c.get("seconds", 0))]
	return str(c.get("kind", ""))


static func _minutes(m: float) -> String:
	if is_equal_approx(m, roundf(m)):
		return "%d minute%s" % [int(m), "s" if int(m) != 1 else ""]
	return "%d:%02d" % [int(m), int(roundf((m - floorf(m)) * 60.0))]


## Short key-rule lines for the mode card and the HUD tooltip.
func summary() -> Array[String]:
	var out: Array[String] = []
	if not economy_enabled:
		out.append("No economy" + (": %d-point army" % army_budget if army_budget > 0 else ""))
	else:
		var res := ""
		if not start_resources.is_empty():
			res = "%d food, %d minerals" % [int(start_resources.get("food", 0)), int(start_resources.get("minerals", 0))]
		var workers := "%d workers" % start_workers if start_workers >= 0 else "faction workers"
		out.append("Start: %s%s" % [workers, (", " + res) if not res.is_empty() else ""])
		if army_budget > 0:
			out.append("Starting army: %d points" % army_budget)
		if gather_rate_pct != 100:
			out.append("Gathering x%.1f" % (gather_rate_pct / 100.0))
	out.append("Raids: %s" % pressure)
	out.append("Fog: %s   Day/night: %s" % [fog, "on" if day_night else "off"])
	if heroes_allowed:
		out.append("Heroes to level %d%s" % [hero_max_level,
			(", start at %d" % hero_start_level) if hero_start_level > 1 else ""])
	else:
		out.append("No heroes")
	if evo_xp_gating:
		out.append("Evolution earned in combat")
	if waves_enabled:
		out.append("Waves every %d s%s" % [int(wave_interval_seconds),
			(", %d waves" % wave_max) if wave_max > 0 else ""])
	out.append("Speed: %s" % game_speed)
	return out


# --- Determinism ---

## Canonical JSON with sorted keys: two peers agree on the hash only when they
## agree on every rule.
func hash_into(h: StateHash) -> void:
	h.add_str(mode_id)
	h.add_str(JSON.stringify(_dict, "", true))
	h.add_str(mods_hash)


## What a replay header or a lobby must carry to rebuild these rules:
## {mode, rules (canonical block), mods (load order), mods_hash}.
func match_record() -> Dictionary:
	return {"mode": mode_id, "rules": to_dict(), "mods": mods.duplicate(), "mods_hash": mods_hash}


## Rules from a match_record (replays, joining a lobby).
static func from_record(rec: Dictionary):
	var r = from_dict(rec.get("rules", {}) if rec.get("rules") is Dictionary else {})
	r.mode_id = str(rec.get("mode", ""))
	r.mods.assign(rec.get("mods", []) if rec.get("mods") is Array else [])
	r.mods_hash = str(rec.get("mods_hash", ""))
	return r
