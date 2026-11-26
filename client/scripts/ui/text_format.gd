## Fills the placeholders in player-facing data text ("{damage} acid damage")
## from the same raw data object, so tooltips never drift from balance.
##
## GDScript twin of tools/text_format.py (the validator uses that one to prove
## every placeholder in data resolves). Keep both in step; the vocabulary and
## writing rules are in docs/TEXT_STYLE.md.
##
## Typical use from the UI:
##   TextFormat.text("unit", "ant_spitter", "tooltip")
##   TextFormat.text("ability", "queen_formic_spray", "description", rank)
##   TextFormat.form_text("hero_queen_ant", "hero_queen_ant_hybrid", "tooltip")
##   TextFormat.effect_text("queen_formic_spray", 1, "description", rank)
##   TextFormat.glossary("supply")  # {"term", "short", "long"}
## The sim's defs keep only the unformatted strings; this reads the raw JSON
## once (cached) because placeholders name data fields, not sim fields.
extends RefCounted

const DataLoader = preload("res://sim/data_loader.gd")

const MODIFIERS := ["pct", "abs"]
## Short names -> candidate paths, first present wins; "path|mod" carries a
## default modifier. Same table as ALIASES in tools/text_format.py.
const ALIASES := {
	"damage": ["attack.dmg", "base_stats.attack.dmg", "effects[damage].amount"],
	"range": ["range", "attack.range", "base_stats.attack.range"],
	"cooldown": ["cooldown", "attack.cooldown", "base_stats.attack.cooldown"],
	"splash": ["attack.splash_radius", "base_stats.attack.splash_radius"],
	"damage_type": ["attack.damage_type", "base_stats.attack.damage_type"],
	"attack_kind": ["attack.kind", "base_stats.attack.kind"],
	"hp": ["hp", "base_stats.hp"],
	"armor": ["armor", "base_stats.armor"],
	"armor_type": ["armor_type", "base_stats.armor_type"],
	"speed": ["speed", "base_stats.speed"],
	"mana": ["mana", "base_stats.mana"],
	"radius": ["radius"],
	"duration": ["duration", "effects[stat_mod].duration", "effects[dot].duration",
		"effects[stun].duration", "effects[root].duration", "effects[hot].duration",
		"effects[heal_zone].duration"],
	"hps": ["hps", "effects[hot].hps", "effects[heal_zone].hps"],
	"threshold": ["autocast_threshold"],
	"heal": ["effects[heal].amount"],
	"dps": ["dps", "effects[dot].dps"],
	"stun": ["effects[stun].duration"],
	"root": ["effects[root].duration"],
	"slow": ["effects[stat_mod:speed].mul|pct"],
	"count": ["count", "effects[spawn_eggs].count", "effects[summon].count"],
	"hatch": ["delay", "effects[spawn_eggs].delay"],
	"life": ["effects[spawn_eggs].duration", "effects[summon].duration"],
	"knockback": ["effects[knockback].distance"],
	"time": ["time", "build.time", "build_time"],
	"workers": ["build.workers_required"],
	"workers_max": ["build.workers_max"],
	"income": ["income.food"],
	"travel_time": ["tunnel.travel_time"],
	"capacity": ["tunnel.capacity"],
	"gather": ["gather.amount"],
}
## Data folder name -> kind, nearest ancestor wins (same rule as the loader).
const KIND_BY_DIR := {"units": "unit", "buildings": "building", "mutations": "mutation",
	"heroes": "hero", "abilities": "ability"}

static var _regex: RegEx
static var _selector: RegEx
## kind -> id -> raw Dictionary, and the glossary by id; filled on first use.
static var _index: Dictionary = {}
static var _glossary: Dictionary = {}
static var _loaded_from := ""


## Formatted `field` ("description" or "tooltip") of a data entry, or "".
## rank > 0 shows that ability rank only; 0 shows every rank ("90/145/200").
static func text(kind: String, id: String, field := "tooltip", rank := 0) -> String:
	var src := entry(kind, id)
	return render(str(src.get(field, "")), src, rank)


## Text of a hero's hybrid form; placeholders fall back to the hero's data.
static func form_text(hero_id: String, form_id: String, field := "tooltip") -> String:
	var hero := entry("hero", hero_id)
	for f: Variant in hero.get("forms", []):
		if f is Dictionary and str(f.get("id", "")) == form_id:
			return render(str(f.get(field, "")), f, 0, hero)
	return ""


## Text of the status (buff or debuff) left by effect `index` of an ability.
static func effect_text(ability_id: String, index: int, field := "description", rank := 0) -> String:
	var ab := entry("ability", ability_id)
	var effects: Array = ab.get("effects", [])
	if index < 0 or index >= effects.size() or not effects[index] is Dictionary:
		return ""
	return render(str(effects[index].get(field, "")), effects[index], rank, ab)


## Glossary entry {"id", "term", "short", "long"} from data/glossary.json, or {}.
static func glossary(id: String) -> Dictionary:
	_ensure_loaded()
	return _glossary.get(id, {})


## Every glossary entry, in file order.
static func glossary_entries() -> Array:
	_ensure_loaded()
	return _glossary.values()


## Raw data object of `kind` ("unit", "building", "mutation", "hero",
## "ability") and `id`, or {} when unknown.
static func entry(kind: String, id: String) -> Dictionary:
	_ensure_loaded()
	return _index.get(kind, {}).get(id, {})


## Fill every placeholder in `template` from `src`, then `parent`. An unknown
## field is left visible as "{name}" (tools/validate.py keeps data free of those).
static func render(template: String, src: Dictionary, rank := 0, parent: Dictionary = {}) -> String:
	if template.find("{") < 0:
		return template
	if _regex == null:
		_regex = RegEx.create_from_string("\\{([a-z_][a-z0-9_.:\\[\\]]*)(?:\\|([a-z_]+))?\\}")
		_selector = RegEx.create_from_string("^([a-z_]+)\\[([a-z_]+)(?::([a-z_]+))?\\]$")
	var out := ""
	var at := 0
	for m: RegExMatch in _regex.search_all(template):
		out += template.substr(at, m.get_start() - at)
		var value: Variant = resolve(m.get_string(1), m.get_string(2), src, rank, parent)
		out += value if value != null else m.get_string()
		at = m.get_end()
	return out + template.substr(at)


## One placeholder's text, or null when it does not resolve.
static func resolve(name: String, modifier: String, src: Dictionary, rank := 0,
		parent: Dictionary = {}) -> Variant:
	if not modifier.is_empty() and not MODIFIERS.has(modifier):
		return null
	var candidates: Array = ALIASES.get(name, [name])
	for scope: Dictionary in [src, parent]:
		if scope.is_empty():
			continue
		for cand: String in candidates:
			var parts := cand.split("|")
			var found := _lookup(scope, parts[0])
			if found.is_empty():
				continue
			var mod := modifier if not modifier.is_empty() else (parts[1] if parts.size() > 1 else "")
			return _format(found[0], found[1], mod, rank, _max_level(src, parent))
	return null


## "40 food, 50 minerals"; nothing to pay -> "free".
static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k: String in cost:
		var v: Variant = cost[k]
		if (v is float or v is int) and v != 0:
			parts.append("%s %s" % [number_text(v), k])
	return ", ".join(parts) if not parts.is_empty() else "free"


## 12 -> "12", 1.5 -> "1.5", 1.2000001 -> "1.2" (two decimals at most).
static func number_text(value: float) -> String:
	var v := snappedf(value, 0.01)
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))  # also turns -0 into 0
	var t := "%.2f" % v
	return t.rstrip("0").rstrip(".")


## [container, key] holding the value at `path`, or [] when absent.
static func _lookup(obj: Dictionary, path: String) -> Array:
	var node: Variant = obj
	var container: Variant = null
	var key: Variant = null
	var segs := path.split(".")
	for seg in segs:
		container = node
		var sel := _selector.search(seg)
		if sel != null:
			var items: Variant = node.get(sel.get_string(1)) if node is Dictionary else null
			if not items is Array:
				return []
			node = null
			for e: Variant in items:
				if e is Dictionary and str(e.get("type", "")) == sel.get_string(2) \
						and (sel.get_string(3).is_empty() or str(e.get("stat", "")) == sel.get_string(3)):
					node = e
					break
			if node == null:
				return []
			container = null
			key = null
			continue
		if node is Array and seg.is_valid_int():
			if int(seg) >= (node as Array).size():
				return []
			key = int(seg)
			node = node[key]
		elif node is Dictionary and (node as Dictionary).has(seg):
			key = seg
			node = node[seg]
		else:
			return []
	if container == null or node is bool:
		return []
	if node is float or node is int or node is String or (node is Dictionary and segs[-1] == "cost"):
		return [container, key]
	return []


static func _max_level(src: Dictionary, parent: Dictionary) -> int:
	for scope: Dictionary in [src, parent]:
		if scope.has("effects") and (scope.get("max_level") is float or scope.get("max_level") is int):
			return int(scope["max_level"])
	return 1


static func _format(container: Variant, key: Variant, modifier: String, rank: int, ranks: int) -> String:
	var value: Variant = container[key]
	if value is Dictionary:
		return cost_text(value)
	if value is String:
		return value
	var step: Variant = container.get("%s_per_level" % key) if container is Dictionary else null
	if (step is float or step is int) and step != 0 and ranks > 1:
		if rank > 0:
			return _number(value + step * (mini(rank, ranks) - 1), modifier)
		var parts: Array[String] = []
		for i in ranks:
			parts.append(_number(value + step * i, modifier))
		return "/".join(parts)
	return _number(value, modifier)


static func _number(value: float, modifier: String) -> String:
	if modifier == "pct":
		return number_text(absf(value - 1.0) * 100.0) + "%"
	if modifier == "abs":
		return number_text(absf(value))
	return number_text(value)


static func _ensure_loaded() -> void:
	var dir := DataLoader.default_data_dir()
	if _loaded_from == dir:
		return
	_loaded_from = dir
	_index = {}
	_glossary = {}
	_scan(dir, "")
	var gloss: Variant = _read_json(dir.path_join("glossary.json"))
	for g: Variant in (gloss if gloss is Array else []):
		if g is Dictionary and g.has("id"):
			_glossary[str(g["id"])] = g


static func _scan(dir: String, kind: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(sub), KIND_BY_DIR.get(sub, kind))
	if kind.is_empty():
		return
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var root: Variant = _read_json(dir.path_join(f))
		for d: Variant in (root if root is Array else [root]):
			if d is Dictionary and d.has("id"):
				if not _index.has(kind):
					_index[kind] = {}
				_index[kind][str(d["id"])] = d


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))
