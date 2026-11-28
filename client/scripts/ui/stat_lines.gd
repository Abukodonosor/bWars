## Combat stats for the centre panel and Shift cards, read from loaded data
## and the live entity (buffs, hero levels): damage with its type and attack
## kind, cooldown, DPS, range, armor with its type, HP and regen, speed,
## supply, attributes, bonus damage. Also the damage-table tooltips: what a
## damage type does to each armor type, and what an armor type takes. No
## numbers are hard-coded; colours per type are, and a test checks every
## type in data has one.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")

const DAMAGE_COLORS := {"bite": Color("e8d8b0"), "chitin": Color("c8a070"), "acid": Color("9be84a"),
	"poison": Color("b06ae8"), "pierce": Color("6ab8ff")}
const ARMOR_COLORS := {"light": Color("d8d8c8"), "medium": Color("e8b060"), "armored": Color("8aa0b8"),
	"hero": Color("ffd34a"), "structure": Color("b08a6a"), "fortified": Color("9a9488")}
const UP := Color("4dff5e")
const DOWN := Color("ff5a48")


static func damage_color(t: String) -> Color:
	return DAMAGE_COLORS.get(t, Color.WHITE)


static func armor_color(t: String) -> Color:
	return ARMOR_COLORS.get(t, Color.WHITE)


## Stats of a live unit `e` (buffs and levels applied) or, when `e` is
## null, of unit type `unit_id` from data alone.
static func unit_stats(world: World, e: Entity, unit_id := "") -> Dictionary:
	var d: GameData.UnitDef = world.data.units[e.type_id if e != null else unit_id]
	var s := {"name": d.name}
	var dmg_base := d.attack_damage
	var dmg := world.abilities.attack_damage(e, dmg_base) if e != null else dmg_base
	var cd_base := d.attack_cooldown_ticks
	var cd := world.abilities.attack_cooldown(e, cd_base) if e != null else cd_base
	s["damage_base"] = dmg_base
	s["damage"] = dmg
	s["damage_type"] = d.damage_type
	s["attack_kind"] = "ranged" if d.attack_kind == GameData.ATTACK_RANGED else "melee"
	s["cooldown"] = float(cd) / World.TICK_RATE
	s["cooldown_base"] = float(cd_base) / World.TICK_RATE
	s["dps"] = float(dmg) / maxf(s["cooldown"], 0.05) if dmg > 0 and cd > 0 else 0.0
	s["range"] = Fixed.to_float(d.attack_range)
	s["range_text"] = "Melee" if s["attack_kind"] == "melee" else "%.1f" % s["range"]
	s["armor_base"] = d.armor
	s["armor"] = world._armor(e) if e != null else d.armor
	s["armor_type"] = d.armor_type
	s["max_hp"] = world.max_hp(e) if e != null else d.hp
	s["hp"] = e.hp if e != null else d.hp
	s["regen"] = d.hp_regen_milli * World.TICK_RATE / 1000.0
	s["speed_base"] = Fixed.to_float(d.speed) * World.TICK_RATE
	s["speed"] = Fixed.to_float(e.speed if e != null and e.speed > 0 else d.speed) * World.TICK_RATE
	s["supply"] = d.supply
	s["bonus_vs"] = d.bonus_vs
	s["attrs"] = []
	if e != null and world.heroes.record_of(e) != null:
		var st = world.heroes.stats(e)
		if not st.primary.is_empty():
			s["attrs"] = [["STR", st.str_pts, st.primary == "str"], ["AGI", st.agi_pts, st.primary == "agi"],
				["INT", st.int_pts, st.primary == "int"]]
	return s


## "13" or "13 (+4)" / "13 (-2)" with the change coloured (BBCode).
static func modified(base: float, now: float, fmt := "%d") -> String:
	var text := fmt % now
	if is_equal_approx(base, now):
		return text
	var diff := now - base
	return "%s [color=#%s](%s%s)[/color]" % [text, (UP if diff > 0 else DOWN).to_html(false),
		"+" if diff > 0 else "-", fmt % absf(diff)]


## Hover text for a damage type: its row of the damage table, bonus damage.
static func damage_tooltip(data: GameData, damage_type: String, bonus_vs: Dictionary = {}) -> String:
	var parts := PackedStringArray()
	for a: String in GameData.ARMOR_TYPES:
		parts.append("%d%% vs %s" % [data.damage_percent(damage_type, a), a.capitalize()])
	var out := "%s damage deals %s." % [damage_type.capitalize(), ", ".join(parts)]
	if not bonus_vs.is_empty():
		var b := PackedStringArray()
		for tag: String in bonus_vs:
			b.append("%d%% vs %s units" % [int(bonus_vs[tag]), tag])
		out += "\nBonus: " + ", ".join(b) + "."
	return out


## Hover text for an armor type and value: its column of the damage table
## and how the armor value cuts the rest.
static func armor_tooltip(data: GameData, armor_type: String, armor: int) -> String:
	var parts := PackedStringArray()
	for t: String in GameData.DAMAGE_TYPES:
		parts.append("%s %d%%" % [t, data.damage_percent(t, armor_type)])
	var per := armor_step()
	var kept := World.damage_against(100000, armor) / 1000.0
	return "%s armor takes: %s.\nArmor %d then keeps %.0f%% of it: damage × 100 / (100 + %d × armor), at least 1." % [
		armor_type.capitalize(), ", ".join(parts), armor, kept, per]


## Damage lost per armor point in the sim's formula (read back from
## World.damage_against so the text follows the code).
static func armor_step() -> int:
	return roundi(100.0 * 100000.0 / World.damage_against(100000, 1) - 100.0)


## Plain lines (Shift card, tests): damage, range and DPS; armor; the rest.
static func lines(s: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if s["damage"] > 0:
		out.append("Damage %d %s (%s)   Cooldown %.2fs   DPS %.1f   Range %s" % [s["damage"], s["damage_type"],
			s["attack_kind"], s["cooldown"], s["dps"], s["range_text"]])
	out.append("Armor %d %s   HP %d / %d%s   Speed %.1f   Supply %d" % [s["armor"], s["armor_type"], s["hp"], s["max_hp"],
		"  (+%.1f/s)" % s["regen"] if s["regen"] > 0.0 else "", s["speed"], s["supply"]])
	return out


## Agent O's icon library when present (client/scripts/ui/icon_library.gd,
## icon(id) -> Texture2D), else null and callers draw a coloured chip.
static func icon(id: String) -> Texture2D:
	const PATH := "res://scripts/ui/icon_library.gd"
	if not ResourceLoader.exists(PATH):
		return null
	var lib: Variant = load(PATH)
	return lib.icon(id) if lib != null and lib.has_method("icon") else null
