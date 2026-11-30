## Short text tags drawn INSIDE every command-card icon (and spell slot),
## on top of the art in its top-right corner, always visible, so a player sees at a glance what a button is for. One
## colour per tag everywhere. Everything is read from existing data; this
## file is the one mapping:
##   buildings  SUPL ECO MUT HERO BASE DEF UPG UTL   (data "role"; main base
##              BASE; altars, taverns and hero summoners HERO)
##   units      WORK MELEE RANGE CASTER FLY SIEGE TANK HERO  (train / mutate)
##   research   ATK ARM TECH UPG   (upgrade effects' stat; hero and tier lines TECH)
##   spells     ATK DEF HEAL BUFF ABIL   (ability effects)
## Orders (Move, Stop, Back, Tab, pages) carry no tag.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const CostRow = preload("cost_row.gd")
const ClassBadge = preload("unit_class_badge.gd")

const COLORS := {
	"SUPL": Color("ffcf5a"), "ECO": Color("7ddc4a"), "MUT": Color("d36fd8"), "HERO": Color("ff9a3a"),
	"BASE": Color("e8a33a"), "DEF": Color("9fb4c8"), "UPG": Color("4fb3ff"), "UTL": Color("b9a6e0"),
	"WORK": Color("c9b48a"), "MELEE": Color("e0402f"), "RANGE": Color("4fd64a"), "CASTER": Color("3f8cff"),
	"FLY": Color("7fd8f0"), "SIEGE": Color("c07a3a"), "TANK": Color("8a9aa8"),
	"ATK": Color("ff6a4a"), "ARM": Color("9fb4c8"), "TECH": Color("b06bff"),
	"HEAL": Color("5fe08a"), "BUFF": Color("ffd34a"), "ABIL": Color("c8b8a0"),
}
const NAMES := {"SUPL": "Supply", "ECO": "Economy", "MUT": "Mutation", "HERO": "Hero", "BASE": "Main base",
	"DEF": "Defense", "UPG": "Upgrade", "UTL": "Utility", "WORK": "Worker", "MELEE": "Melee", "RANGE": "Ranged",
	"CASTER": "Caster", "FLY": "Flyer", "SIEGE": "Siege", "TANK": "Tank", "ATK": "Attack", "ARM": "Armor",
	"TECH": "Tech", "HEAL": "Heal", "BUFF": "Buff", "ABIL": "Ability"}
const ROLE_TAGS := {"supply": "SUPL", "economy": "ECO", "mutation": "MUT", "base": "BASE", "defense": "DEF",
	"upgrade": "UPG", "utility": "UTL"}
const INK := Color("120c06")
const DIM := Color("5e5140")
const FONT := 9
const MIN_FONT := 7
const H := 13.0


## Tag for a command-card slot's action, or "" for plain orders. `unit_type`
## is the unit the card acts for: infusions and ascension keep its type.
static func for_action(data: GameData, action: String, arg: String, unit_type := "") -> String:
	match action:
		"build":
			return building(data, data.buildings.get(arg))
		"train":
			return unit(data, arg)
		"mutate", "building_mutate":
			var id := arg.get_slice("@", 0)  # "mutation@aspect" on the Evolve page
			if data.mutations.has(id) and not data.mutations[id].to_unit.is_empty():
				return unit(data, data.mutations[id].to_unit)
			return unit(data, id) if data.units.has(id) else unit(data, unit_type)
		"research":
			return research(data.upgrades.get(arg, {}), arg)
		"base_upgrade":
			return "TECH"
		"learn":
			return ability(data.abilities.get(arg))
	return ""


static func building(data: GameData, b: GameData.BuildingDef) -> String:
	if b == null:
		return ""
	if b.role == "base" or b.base_tier > 0:
		return "BASE"
	if b.has_tag("altar") or b.has_tag("tavern"):
		return "HERO"
	for u: String in b.produces:
		if data.heroes.has(u) or u.begins_with("hero_"):
			return "HERO"
	if ROLE_TAGS.has(b.role):
		return ROLE_TAGS[b.role]
	return "ECO" if not b.income.is_empty() else ("SUPL" if b.supply > 0 else "UTL")


static func unit(data: GameData, id: String) -> String:
	var d: GameData.UnitDef = data.units.get(id)
	if d == null:
		return ""
	if data.heroes.has(id):
		return "HERO"
	if d.has_tag(GameData.TAG_WORKER):
		return "WORK"
	if d.has_tag("air"):
		return "FLY"
	if d.has_tag("siege") or d.has_tag("artillery"):
		return "SIEGE"
	if d.has_tag("tank"):
		return "TANK"
	match ClassBadge.classify(data, id):
		"magic":
			return "CASTER"
		"ranged":
			return "RANGE"
	return "MELEE"


## A research line (raw data/upgrades dictionary): what its effects change.
static func research(u: Dictionary, id: String) -> String:
	if id.contains("hero") or id.contains("tier"):
		return "TECH"
	var stats := {}
	for lv in u.get("levels", []):
		for e in (lv as Dictionary).get("effects", []):
			stats[str((e as Dictionary).get("stat", ""))] = true
	for s: String in stats:
		if s.contains("damage") or s.contains("attack"):
			return "ATK"
	for s: String in stats:
		if s.contains("armor") or s.contains("hp"):
			return "ARM"
	return "UPG"


static func ability(a: GameData.AbilityDef) -> String:
	if a == null:
		return ""
	var kinds := {}
	for e in a.effects:
		kinds[e.type] = e
	for t in ["heal", "hot", "heal_zone", "cleanse"]:
		if kinds.has(t):
			return "HEAL"
	for t in ["damage", "dot", "barrage", "plague"]:
		if kinds.has(t):
			return "ATK"
	for t in ["stun", "root", "taunt", "aggro_pull", "stealth", "burrow", "knockback"]:
		if kinds.has(t):
			return "DEF"
	if kinds.has("stat_mod"):
		return "BUFF" if (kinds["stat_mod"] as GameData.EffectDef).affects != "enemy" else "ATK"
	return "ABIL"


## "Mutation (MUT)": the tag spelled out, for tooltips.
static func full(tag: String) -> String:
	return "%s (%s)" % [NAMES.get(tag, tag), tag] if not tag.is_empty() else ""


## Font size that fits `tag` in `room` px (never below MIN_FONT).
static func font_size(tag: String, room: float) -> int:
	var fs := FONT
	while fs > MIN_FONT and _text_w(tag, fs) + 6.0 > room:
		fs -= 1
	return fs


static func _text_w(tag: String, fs: int) -> float:
	return CostRow.bold_font().get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Room for the pill on the icon's top edge: from the hotkey badge's right
## end (`left`, 0 = no key) to the icon's right edge.
static func _room(icon: Rect2, left: float) -> float:
	return icon.end.x - 1.0 - maxf(left + 2.0, icon.position.x + 1.0)


## The pill's rect: INSIDE the icon art (`icon`, local to the button), in
## its top-right corner, 1 px in from the art's edges.
static func pill_rect(tag: String, icon: Rect2, left: float) -> Rect2:
	var w := _text_w(tag, font_size(tag, _room(icon, left))) + 6.0
	return Rect2(icon.end.x - w - 1.0, icon.position.y + 1.0, w, H)


## Paints the pill on top of the icon art: tag colour background with a
## dark rim, bold dark text (grey when dim). Returns its rect.
static func draw(ci: CanvasItem, tag: String, icon: Rect2, left: float, dim := false) -> Rect2:
	if tag.is_empty():
		return Rect2()
	var r := pill_rect(tag, icon, left)
	var fs := font_size(tag, _room(icon, left))
	var bg: Color = COLORS.get(tag, COLORS["ABIL"]) if not dim else DIM
	ci.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.75))
	ci.draw_rect(r, bg)
	ci.draw_string(CostRow.bold_font(), Vector2(r.position.x, r.position.y + H / 2.0 + fs * 0.36), tag,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, INK if not dim else Color("2a2218"))
	return r
