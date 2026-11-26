## Match options logic (no Controls): the toggles and sliders of the match
## setup's Options panel, read from and written back as a partial Rules
## block over a preset mode (data/modes; Classic Strategy by default).
## Tested headless in client/tests/test_match_options.gd.
extends RefCounted

const Rules = preload("res://sim/rules.gd")
const Settings = preload("res://scripts/settings.gd")
const GameSpeed = preload("res://sim/game_speed.gd")

const PRIMARY := "classic"
const SECTION := "match"

## [id, label, kind, choices or [min, max, step], tooltip]
const OPTIONS := [
	["fog", "Fog of war", "enum", ["normal", "explored", "off"], "Normal: black until explored. Explored only: terrain known. Off: no fog."],
	["day_night", "Day and night", "bool", [], "Bugs fight differently by day and by night."],
	["raids", "Raids and neutral pressure", "enum", ["off", "low", "normal", "high"], "How often neutral bugs raid your bases."],
	["creeps", "Neutral creeps", "bool", [], "Creep camps on the map (experience, loot)."],
	["heroes", "Heroes", "bool", [], "Hero leaders with levels and abilities."],
	["hero_level", "Hero max level", "int", [1, 10, 1], ""],
	["xp_gating", "Evolution needs combat experience", "bool", [], "Higher mutations unlock through hits, kills and battles."],
	["loot", "Loot pickups", "bool", [], "Creeps drop pickups."],
	["resources", "Starting resources (%)", "int", [25, 400, 25], "Of the faction's normal start."],
	["speed", "Game speed", "enum", ["slow", "normal", "fast", "faster"], ""],
	["win", "Win condition", "enum", ["destroy_all_buildings", "destroy_main_base", "survive"], ""],
	["survive_minutes", "Survive (minutes)", "int", [5, 60, 5], "Used by the Survive win condition."],
	["time_limit", "Time limit (minutes, 0 = none)", "int", [0, 120, 5], "At the limit the most kills wins."],
]
const LABELS := {"normal": "Normal", "explored": "Explored only", "off": "Off", "low": "Low", "high": "High",
	"slow": "Slow", "fast": "Fast", "faster": "Faster", "destroy_all_buildings": "Destroy all buildings",
	"destroy_main_base": "Destroy the main base", "survive": "Survive N minutes"}
## Start resources a 100% Classic start gives when a preset uses the faction's.
const FACTION_START := {"food": 200, "minerals": 200}


static func option(id: String) -> Array:
	for o: Array in OPTIONS:
		if o[0] == id:
			return o
	return []


static func label_of(value: String) -> String:
	return LABELS.get(value, value.capitalize())


static func find_mode(modes: Array, id: String) -> Dictionary:
	for m: Dictionary in modes:
		if str(m.get("id", "")) == id:
			return m
	return {}


## Modes for the Options Presets dropdown ("preset": true), Classic first.
static func presets(modes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in modes:
		if bool(m.get("preset", false)) or str(m.get("id", "")) == PRIMARY:
			out.append(m)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := 0 if a["id"] == PRIMARY else 1
		var pb := 0 if b["id"] == PRIMARY else 1
		if pa != pb:
			return pa < pb
		var oa := int(a.get("order", 0))
		var ob := int(b.get("order", 0))
		return oa < ob or (oa == ob and str(a["id"]) < str(b["id"])))
	return out


## Option values ({id: value}) a mode starts with.
static func defaults(mode: Dictionary) -> Dictionary:
	var r = Rules.from_mode(mode)
	var win := "destroy_all_buildings"
	if r.has_win("survive"):
		win = "survive"
	elif r.has_win("destroy_main_base"):
		win = "destroy_main_base"
	return {"fog": r.fog, "day_night": r.day_night, "raids": "high" if r.pressure == "brutal" else r.pressure,
		"creeps": r.neutral_density_pct > 0, "heroes": r.heroes_allowed, "hero_level": r.hero_max_level,
		"xp_gating": r.evo_xp_gating, "loot": r.loot, "resources": 100, "speed": mode_speed(mode), "win": win,
		"survive_minutes": int(r.win("survive").get("minutes", 15)), "time_limit": int(r.time_limit_minutes)}


## The mode's own speed, or the player's saved speed (Options) when the
## mode leaves it alone (Classic: the original pace).
static func mode_speed(mode: Dictionary) -> String:
	var rules: Variant = mode.get("rules", {})
	if rules is Dictionary and (rules as Dictionary).has("game_speed"):
		return str(rules["game_speed"])
	return GameSpeed.name_of(Settings.load_speed())


## The partial rules block for `values` over `mode`: only what differs.
static func to_overrides(mode: Dictionary, values: Dictionary) -> Dictionary:
	var base := defaults(mode)
	var r = Rules.from_mode(mode)
	var out := {}
	for id: String in values:
		if not base.has(id) or Rules._same(base[id], values[id]):
			continue
		var v: Variant = values[id]
		match id:
			"fog": out["fog"] = v
			"day_night": out["day_night"] = {"enabled": bool(v)}
			"raids": out["raids"] = {"pressure": v}
			"creeps": out["neutrals"] = {"density_percent": 100 if bool(v) else 0}
			"heroes": _put(out, "heroes", "allowed", bool(v))
			"hero_level": _put(out, "heroes", "max_level", int(v))
			"xp_gating": _put(out, "evolution", "xp_gating", bool(v))
			"loot": out["loot"] = bool(v)
			"speed": out["game_speed"] = v
			"time_limit": out["time_limit_minutes"] = int(v)
			"resources":
				var start: Dictionary = r.start_resources if not r.start_resources.is_empty() else FACTION_START
				var scaled := {}
				for k: String in start:
					scaled[k] = int(start[k]) * int(v) / 100
				_put(out, "economy", "start_resources", scaled)
				if r.income_cap > 0:
					_put(out, "economy", "income_cap", maxi(r.income_cap, int(scaled.values().max())))
	if not Rules._same(base["win"], values.get("win", base["win"])) \
			or not Rules._same(base["survive_minutes"], values.get("survive_minutes", base["survive_minutes"])):
		out["win_conditions"] = win_conditions(str(values.get("win", base["win"])),
			int(values.get("survive_minutes", base["survive_minutes"])))
	return out


static func win_conditions(kind: String, minutes: int) -> Array:
	if kind == "survive":
		return [{"kind": "survive", "minutes": minutes}, {"kind": "destroy_all_buildings"}]
	return [{"kind": kind}]


static func _put(out: Dictionary, section: String, key: String, v: Variant) -> void:
	if not out.has(section):
		out[section] = {}
	out[section][key] = v


## Launch flags for the chosen mode and option values.
static func flags(mode: Dictionary, values: Dictionary) -> PackedStringArray:
	var o := to_overrides(mode, values)
	var out := PackedStringArray(["--mode=%s" % str(mode.get("id", PRIMARY))])
	if not o.is_empty():
		out.append("--rules=%s" % JSON.stringify(o, "", true))
	# Speed only when the mode or the player sets one; else game.gd uses the saved speed.
	var rules: Variant = mode.get("rules", {})
	if o.has("game_speed") or (rules is Dictionary and (rules as Dictionary).has("game_speed")):
		out.append("--speed=%s" % Rules.from_mode(mode, o).game_speed)
	out.append("--fog=%s" % Rules.from_mode(mode, o).fog)
	return out


## Sides ({value, faction, species}) and maps ({id, players}) a mode allows.
static func filter_sides(sides: Array, rules) -> Array:
	return sides.filter(func(s: Dictionary) -> bool:
		return rules.side_allowed(str(s["value"]), str(s.get("faction", s["value"])), s.get("species", false)))


static func filter_maps(maps: Array, rules) -> Array:
	return maps.filter(func(m: Dictionary) -> bool:
		return rules.map_allowed({"id": m.get("id", ""), "players": m.get("players", 2)}))


## Saved [match]: {mode, values} (values only differ from the mode defaults).
static func load_saved(file: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	var v: Variant = cfg.get_value(SECTION, "values", {})
	return {"mode": str(cfg.get_value(SECTION, "mode", PRIMARY)), "values": v if v is Dictionary else {}}


static func save(mode_id: String, values: Dictionary, file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(SECTION, "mode", mode_id)
	cfg.set_value(SECTION, "values", values)
	return cfg.save(f)
