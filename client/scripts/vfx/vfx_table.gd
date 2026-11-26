## Loads client/assets/vfx/vfx_table.json and answers "which effect, in which
## colour, for this ability / event / projectile". Pure lookups, no nodes.
## Abilities without an entry (or without a slot) fall back to the "generic"
## block, tinted from what the ability does (heals green, damage-over-time
## poison), so new data always gets *some* visual.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")

const DEFAULT_PATH := "res://assets/vfx/vfx_table.json"
const EFFECTS_DIR := "res://scripts/vfx/effects/"
## Ability slots, in the order they fire. See docs/VFX.md.
const SLOTS := ["cast", "release", "missile", "area", "channel", "hit", "aura"]
const QUALITY_NAMES := ["low", "medium", "high"]

var raw: Dictionary = {}
var errors: Array[String] = []
var _palette: Dictionary = {}


static func load_table(path := DEFAULT_PATH) -> RefCounted:
	var t = new()
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if parsed is Dictionary:
		t.raw = parsed
	else:
		t.errors.append("cannot read %s" % path)
	t._index()
	return t


func _index() -> void:
	for k: String in raw.get("palette", {}):
		_palette[k] = Color(str(raw["palette"][k]))
	for id: String in effects():
		var entry: Dictionary = effects()[id]
		if not ResourceLoader.exists(script_path(id)):
			errors.append("effect %s: missing script %s" % [id, script_path(id)])
		for slot_key in ["priority", "cap"]:
			if not entry.has(slot_key):
				errors.append("effect %s: missing %s" % [id, slot_key])
	for id: String in raw.get("abilities", {}):
		_check_slots("ability " + id, raw["abilities"][id])
	_check_slots("generic", raw.get("generic", {}))
	for ev: String in raw.get("events", {}):
		_check_effect("event " + ev, str(raw["events"][ev].get("effect", "")))
	for k in QUALITY_NAMES:
		if not raw.get("quality", {}).has(k):
			errors.append("quality tier %s missing" % k)


func _check_slots(where: String, entry: Dictionary) -> void:
	for slot: String in SLOTS:
		if entry.has(slot):
			_check_effect("%s.%s" % [where, slot], str(entry[slot]))
	if entry.has("color") and not _palette.has(str(entry["color"])):
		errors.append("%s: unknown colour %s" % [where, entry["color"]])


func _check_effect(where: String, id: String) -> void:
	if not effects().has(id):
		errors.append("%s: unknown effect '%s'" % [where, id])


func effects() -> Dictionary:
	return raw.get("effects", {})


func effect(id: String) -> Dictionary:
	return effects().get(id, {})


func script_path(effect_id: String) -> String:
	return EFFECTS_DIR + str(effect(effect_id).get("script", effect_id)) + ".gd"


func color(name: String) -> Color:
	return _palette.get(name, _palette.get("arcane", Color.WHITE))


func has_color(name: String) -> bool:
	return _palette.has(name)


func quality_tier(index: int) -> Dictionary:
	return raw.get("quality", {}).get(QUALITY_NAMES[clampi(index, 0, 2)], {})


func event_entry(type: String) -> Dictionary:
	return raw.get("events", {}).get(type, {})


## True when the ability has its own table entry (not only the generic one).
func has_ability(ability_id: String) -> bool:
	return raw.get("abilities", {}).has(ability_id)


## Effect id for one slot of an ability, or "" for none. An explicit entry
## wins; a missing entry uses the generic slot when the ability's shape needs
## it (area only with a radius, missile only at a unit, aura only for auras).
func ability_slot(a: GameData.AbilityDef, slot: String) -> String:
	var entry: Dictionary = raw.get("abilities", {}).get(a.id, {})
	if not entry.is_empty():
		return str(entry.get(slot, ""))
	var g: Dictionary = raw.get("generic", {})
	match slot:
		"cast":
			return str(g["cast"]) if not a.is_passive() and not a.is_aura() else ""
		"release":
			return str(g["release"]) if a.kind == "target" and a.target == "self" and a.radius == 0 else ""
		"missile":
			return str(g["missile"]) if a.kind == "target" and a.needs_unit() else ""
		"area":
			if a.radius <= 0 or a.is_aura():
				return ""
			return "heal_pulse" if _heals(a) and effects().has("heal_pulse") else str(g["area"])
		"aura":
			return str(g["aura"]) if a.is_aura() else ""
		"channel":
			return str(g["channel"]) if a.channel_ticks > 0 else ""
	return ""


## Palette name for an ability: its entry's colour, else derived.
func ability_color_name(a: GameData.AbilityDef) -> String:
	var entry: Dictionary = raw.get("abilities", {}).get(a.id, {})
	if entry.has("color"):
		return str(entry["color"])
	var g: Dictionary = raw.get("generic", {})
	if _heals(a):
		return str(g.get("heal_color", "heal"))
	for f in a.effects:
		if f.type == "dot":
			return str(g.get("dot_color", "poison"))
	return str(g.get("color", "arcane"))


func ability_color(a: GameData.AbilityDef) -> Color:
	return color(ability_color_name(a))


func cast_anim(a: GameData.AbilityDef) -> String:
	var entry: Dictionary = raw.get("abilities", {}).get(a.id, {})
	return str(entry.get("cast_anim", raw.get("generic", {}).get("cast_anim", "cast")))


## {"trail", "impact", "color"} for a combat projectile: by shooter type,
## then damage type, then the generic block.
func projectile_style(attacker_type: String, damage_type: String) -> Dictionary:
	var p: Dictionary = raw.get("projectiles", {})
	var by_unit: Dictionary = p.get("by_unit", {})
	if by_unit.has(attacker_type):
		return by_unit[attacker_type]
	var by_dt: Dictionary = p.get("by_damage_type", {})
	if by_dt.has(damage_type):
		return by_dt[damage_type]
	return p.get("generic", {})


func damage_color(damage_type: String) -> Color:
	return color(str(raw.get("damage_colors", {}).get(damage_type, "arcane")))


func stat_color(stat: String) -> Color:
	return color(str(raw.get("stat_colors", {}).get(stat, "arcane")))


func ichor_color(type_id: String) -> Color:
	var by_prefix: Dictionary = raw.get("ichor_by_prefix", {})
	for prefix: String in by_prefix:
		if type_id.begins_with(prefix):
			return color(str(by_prefix[prefix]))
	return color("ichor_ant")


static func _heals(a: GameData.AbilityDef) -> bool:
	for f in a.effects:
		if f.type in ["heal", "hot", "heal_zone"]:
			return true
	return false
