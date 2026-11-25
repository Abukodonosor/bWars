## Text about unit, building and mutation definitions for tooltips and the
## centre panel: stat lines, what a mutation changes, descriptions from data.
## Pure functions over GameData.
extends RefCounted

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")


## The data description (units, buildings, abilities, heroes), or "".
## Reads the field defensively so older data without it still works.
static func description(def: Object) -> String:
	if def == null:
		return ""
	var d: Variant = def.get("description")
	return str(d) if d != null else ""


## Short "what it is good at" line from data, or "".
static func tooltip_line(def: Object) -> String:
	if def == null:
		return ""
	var t: Variant = def.get("tooltip")
	return str(t) if t != null else ""


## "HP 120  Armor 0 (light)  Damage 5 bite, melee  Range 0.9  Speed 2.7"
static func stats_line(d: GameData.UnitDef) -> String:
	var parts: Array[String] = ["HP %d" % d.hp, "Armor %d (%s)" % [d.armor, d.armor_type]]
	if d.attack_damage > 0:
		var kind := "ranged" if d.attack_kind == GameData.ATTACK_RANGED else "melee"
		parts.append("Damage %d %s, %s" % [d.attack_damage, d.damage_type, kind])
		parts.append("Range %.1f" % Fixed.to_float(d.attack_range))
		if d.attack_cooldown_ticks > 0:
			parts.append("Cooldown %.1fs" % (float(d.attack_cooldown_ticks) / World.TICK_RATE))
	parts.append("Speed %.1f" % (Fixed.to_float(d.speed) * World.TICK_RATE))
	if d.air:
		parts.append("Flying")
	return "  ".join(parts)


## What a mutation changes: "HP +240  Armor +2  Damage +8  Speed -0.2".
static func diff_line(from: GameData.UnitDef, to: GameData.UnitDef) -> String:
	var parts: Array[String] = []
	var pairs := [["HP", from.hp, to.hp], ["Armor", from.armor, to.armor],
		["Damage", from.attack_damage, to.attack_damage]]
	for p: Array in pairs:
		if p[2] != p[1]:
			parts.append("%s %+d" % [p[0], p[2] - p[1]])
	if to.attack_range != from.attack_range:
		parts.append("Range %+.1f" % Fixed.to_float(to.attack_range - from.attack_range))
	var ds := (Fixed.to_float(to.speed) - Fixed.to_float(from.speed)) * World.TICK_RATE
	if absf(ds) >= 0.05:
		parts.append("Speed %+.1f" % ds)
	if to.supply != from.supply:
		parts.append("Supply %+d" % (to.supply - from.supply))
	return "  ".join(parts) if not parts.is_empty() else "Same stats"


static func secs(ticks: int) -> float:
	return float(ticks) / World.TICK_RATE
