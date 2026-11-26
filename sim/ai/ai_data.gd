## Bot data from data/ai (docs/BOT.md): personalities (how it plays),
## difficulties (how well it plays) and per-faction plans (build orders, army
## composition by role, evolutions, hero skill order).
##
## Missing files or ids never break a match: every lookup falls back to the
## built-in "medium" / "balanced" values below, so the bot also runs on test
## fixtures and on mods that ship no bot data.
extends RefCounted

const GameData = preload("../game_data.gd")

const DEFAULT_DIFFICULTY := "medium"
const DEFAULT_PERSONALITY := "balanced"
## Other names for difficulties: game modes (data/modes, feat/game-modes) say "normal".
const DIFFICULTY_ALIASES := {"normal": "medium"}

## Roles a unit can fill in an army plan (schema ai_plan role enum).
const ROLES: Array[String] = ["melee", "ranged", "healer", "siege", "trap", "support", "anti_air", "kamikaze"]

const FALLBACK_DIFFICULTY := {
	"id": "medium", "name": "Medium", "order": 3, "plays": true, "attacks": true, "think_ticks": 16,
	"army_ticks": 30, "micro_ticks": 10, "commands_per_tick": 6, "economy_percent": 90, "supply_margin": 3,
	"reaction_ticks": 40, "retreat_hp_percent": 25, "focus_fire": true, "kiting": false, "abilities": true,
	"spread": false, "healer_micro": true, "hero_micro": true, "scouting": true, "reveal_map": false,
}
const FALLBACK_PERSONALITY := {
	"id": "balanced", "name": "Balanced", "attack_ratio": 1.25, "retreat_ratio": 0.7, "min_attack_supply": 16,
	"workers_per_base": 14, "max_workers": 34, "min_gatherers": 8, "towers": 1, "expand_supply": 40,
	"scout_supply": 10, "harass": false, "creep": true, "patience_seconds": 420, "first_attack_seconds": 420,
}
const FALLBACK_ARMY := {"melee": 50, "ranged": 40, "healer": 10}

var personalities: Dictionary = {}
var difficulties: Dictionary = {}
## faction id -> plan file object.
var plans: Dictionary = {}
var errors: Array[String] = []


## <repo>/data/ai, next to the game data.
static func default_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../data/ai").simplify_path()


static func load_dir(ai_dir: String = "") -> RefCounted:
	var d = new()
	if ai_dir.is_empty():
		ai_dir = default_dir()
	d._read(ai_dir.path_join("personalities"), d.personalities)
	d._read(ai_dir.path_join("difficulties"), d.difficulties)
	var by_id := {}
	d._read(ai_dir.path_join("plans"), by_id)
	for id: String in by_id:
		d.plans[str(by_id[id].get("faction", id))] = by_id[id]
	return d


func _read(dir: String, out: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f: String in files:
		if f.get_extension() != "json":
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
		var items: Array = parsed if parsed is Array else [parsed]
		for item: Variant in items:
			if item is Dictionary and item.has("id"):
				out[str(item["id"])] = item
			else:
				errors.append("%s: not a bot data object" % f)


func difficulty(id: String) -> Dictionary:
	id = DIFFICULTY_ALIASES.get(id, id)
	var base: Dictionary = FALLBACK_DIFFICULTY.duplicate()
	base.merge(difficulties.get(id, difficulties.get(DEFAULT_DIFFICULTY, {})), true)
	return base


func personality(id: String) -> Dictionary:
	var base: Dictionary = FALLBACK_PERSONALITY.duplicate()
	base.merge(personalities.get(id, personalities.get(DEFAULT_PERSONALITY, {})), true)
	return base


## The plan for a faction and personality: the personality's fields over the
## faction's "balanced" entry, plus the faction-wide hero fields.
func plan(faction: String, personality_id: String) -> Dictionary:
	var file: Dictionary = plans.get(faction, {})
	var per: Dictionary = file.get("personalities", {})
	var out := {"build_order": [], "army": FALLBACK_ARMY.duplicate(), "prefer": {}, "evolve": {}}
	out.merge(per.get(DEFAULT_PERSONALITY, {}), true)
	if personality_id != DEFAULT_PERSONALITY:
		out.merge(per.get(personality_id, {}), true)
	out["hero_skills"] = file.get("hero_skills", [])
	out["hero_choices"] = file.get("hero_choices", [])
	out["has_evolve"] = per.get(DEFAULT_PERSONALITY, {}).has("evolve") or per.get(personality_id, {}).has("evolve")
	return out


## Difficulty ids, easiest first (menus).
func difficulty_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in difficulties:
		ids.append(id)
	if ids.is_empty():
		ids.append(DEFAULT_DIFFICULTY)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return int(difficulties.get(a, {}).get("order", 0)) < int(difficulties.get(b, {}).get("order", 0)))
	return ids


func personality_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in personalities:
		ids.append(id)
	if ids.is_empty():
		ids.append(DEFAULT_PERSONALITY)
	return ids


## The army role a unit fills, from its tags (docs/BOT.md "Roles").
## "worker", "hero" and "summon" are not army plan roles.
static func role_of(ud: GameData.UnitDef) -> String:
	if ud == null:
		return ""
	if ud.has_tag(GameData.TAG_WORKER):
		return "worker"
	if ud.has_tag(GameData.TAG_HERO):
		return "hero"
	if ud.has_tag("summoned") or ud.has_tag("ground_effect"):
		return "summon"
	if ud.has_tag("healer"):
		return "healer"
	if ud.has_tag("siege") or ud.has_tag("artillery"):
		return "siege"
	if ud.has_tag("trapper"):
		return "trap"
	if ud.has_tag("kamikaze"):
		return "kamikaze"
	if ud.has_tag("support") and ud.attack_damage <= 0:
		return "support"
	if ud.has_tag("anti_air") and ud.is_ranged():
		return "anti_air"
	if ud.is_ranged():
		return "ranged"
	return "melee"
