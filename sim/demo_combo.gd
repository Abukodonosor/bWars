## Turns a combo from data/combos/<id>.json into timed demo tour steps, so the
## tour shows each race's combo straight from the combo data (docs/COMBOS.md).
## Roles, in the order they play:
##   zone    casts its ability on the enemy group (oil, resin, web, mud)
##   carry   a flyer lifts the tank (carry_load) and drops it on the enemy (carry_drop)
##   fire    casts its fire ability at the enemy, or attacks them (fire units ignite)
##   taunt, tank, aggro   cast their (self) ability: enemies are pulled through the zone
##   heal    nothing to order: healers autocast
## Groups are named "<as>_<role>" (one group per unit type).
## The steps use only ordinary tour actions, so they replay deterministically.
extends RefCounted

const DataLoader = preload("data_loader.gd")
const Carry = preload("carry.gd")

## Seconds after the spawn at which each role acts.
const AT := {"zone": 0.6, "carry_load": 0.6, "carry_drop": 2.0, "fire": 1.8, "taunt": 2.4, "charge": 5.0}
const TAUNT_AFTER_DROP := 3.6
const OFFSET := {"zone": [-3.0, -1.5], "fire": [-3.0, 1.5], "heal": [-4.0, 0.0], "carry": [-1.0, 1.2],
	"taunt": [0.0, 0.0], "tank": [0.0, 0.0], "aggro": [-1.0, -1.5]}


static func read(combo_id: String) -> Dictionary:
	var path := DataLoader.default_data_dir().path_join("combos/%s.json" % combo_id)
	if not combo_id.is_valid_filename() or not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## Why the combo cannot play with `data` ("" when it can).
static func missing(data, combo_id: String) -> String:
	var c := read(combo_id)
	if c.is_empty():
		return "unknown combo '%s'" % combo_id
	for s: Dictionary in c.get("steps", []):
		if not data.units.has(str(s.get("unit", ""))):
			return "combo %s: unknown unit '%s'" % [combo_id, s.get("unit", "")]
		if s.has("ability") and not data.abilities.has(str(s["ability"])):
			return "combo %s: unknown ability '%s'" % [combo_id, s["ability"]]
	return ""


## Steps for combo `combo_id` starting at `t0` (seconds) around `at`, against
## the tour group `enemy`; `label` names the groups.
static func expand(combo_id: String, t0: float, at: Array, enemy: String, label: String, data = null) -> Array:
	var c := read(combo_id)
	var out: Array = []
	var spawns: Array = []
	var group_of := {}  # unit id -> group label (a unit can fill two roles)
	var roles: Array = c.get("steps", [])
	var has_carry := roles.any(func(s: Dictionary) -> bool: return s.get("role", "") == "carry")
	for s: Dictionary in roles:
		var role := str(s.get("role", ""))
		var unit := str(s["unit"])
		if group_of.has(unit):
			continue
		group_of[unit] = "%s_%s" % [label, role]
		var o: Array = OFFSET.get(role, [-2.0, 0.0])
		spawns.append({"spawn": unit, "at": [float(at[0]) + o[0], float(at[1]) + o[1]], "as": group_of[unit]})
	out.append({"time": t0, "do": spawns})
	var front := ""
	for s: Dictionary in roles:
		if ["taunt", "tank", "aggro"].has(str(s.get("role", ""))) and front.is_empty():
			front = group_of[str(s["unit"])]
	for s: Dictionary in roles:
		var role := str(s.get("role", ""))
		var g: String = group_of[str(s["unit"])]
		var ab := str(s.get("ability", ""))
		match role:
			"zone":
				out.append(_at(t0 + AT["zone"], {"units": g, "cast": ab, "target": enemy}))
			"carry":
				var rider := _rider(group_of, g, front, data)
				if rider.is_empty():
					continue
				out.append(_at(t0 + AT["carry_load"], {"units": g, "cast": "carry_load", "target": rider}))
				out.append(_at(t0 + AT["carry_drop"], {"units": g, "cast": "carry_drop", "target": enemy}))
			"fire":
				out.append(_at(t0 + AT["fire"], {"units": g, "cast": ab, "target": enemy} if not ab.is_empty()
					else {"units": g, "attack": enemy}))
			"taunt", "tank", "aggro":
				if not ab.is_empty():
					out.append(_at(t0 + (TAUNT_AFTER_DROP if has_carry else AT["taunt"]), {"units": g, "cast": ab}))
	for g: String in group_of.values():
		out.append(_at(t0 + AT["charge"], {"units": g, "attack_move": enemy}))
	return out


static func _at(t: float, action: Dictionary) -> Dictionary:
	return {"time": t, "do": [action]}


## The group the carrier lifts: the front-line unit when it can be lifted,
## else the first other liftable one ("" when none: no carry shown).
static func _rider(group_of: Dictionary, carrier: String, front: String, data) -> String:
	var order: Array = [front] if not front.is_empty() else []
	order.append_array(group_of.keys().map(func(u: String) -> String: return group_of[u]))
	for g: String in order:
		if g == carrier:
			continue
		var unit: String = group_of.find_key(g)
		if data == null or not data.units.has(unit):
			return g
		var tags: Array = data.units[unit].tags
		if not tags.any(func(t: String) -> bool: return Carry.UNLIFTABLE.has(t) or t == "large") \
				and not data.units[unit].air:
			return g
	return ""
