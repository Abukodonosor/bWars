## Heroes, second layer (extends heroes_base.gd): evolution, granted
## abilities and the skill bar, unlocks, and stat bonuses.
extends "heroes_base.gd"

## "Needs Ascension I" while the hero's level has reached a form its
## Ascension research has not opened yet, else "".
func waiting_form(r: HeroRecord) -> String:
	var forms: Array = def_of(r).forms
	for i in forms.size():
		if forms[i]["level"] <= r.level and not _ascended(r, i):
			return "Needs " + ASCENSION_NAMES[mini(i, ASCENSION_NAMES.size() - 1)]
	return ""


## A research finished (research.gd): heroes waiting on Ascension evolve now.
func on_research(player: int) -> void:
	for r in records:
		if r.player != player or r.dead:
			continue
		var e: Entity = world.get_entity(r.entity_id)
		if e != null and e.alive:
			_evolve(e, r)


## Unit type the hero should be right now (base id or the form's id).
func form_type(r: HeroRecord) -> String:
	return str(form_of(r).get("id", r.type_id))


## Abilities granted by reached forms, in form order (never cost points).
func granted_abilities(e: Entity) -> Array[String]:
	var out: Array[String] = []
	var r := record_of(e)
	if r == null:
		return out
	for ab in _grant_order(r, false):
		if not out.has(ab):
			out.append(ab)
	return out


## Abilities that come from forms and unlocks, by level. With `all`, also
## the locked ones and every choice option (the bar shows them greyed so
## hotkeys never shift); otherwise only what this hero has now.
func _grant_order(r: HeroRecord, all: bool) -> Array[String]:
	var h := def_of(r)
	var rows: Array = []
	for fi in h.forms.size():
		var f: Dictionary = h.forms[fi]
		# A form's spells wait for its Ascension like the form itself.
		var at: int = f["level"] if all or _ascended(r, fi) else 1 << 30
		for ab: String in f["abilities"]:
			rows.append([at, ab])
	for i in h.unlocks.size():
		var u: Dictionary = h.unlocks[i]
		if u["kind"] == "ability":
			rows.append([u["level"], u["ability"]])
		elif u["kind"] == "choice":
			for ab: String in u["options"]:
				if all or r.choices.get(i, "") == ab:
					rows.append([u["level"], ab])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[String] = []
	for row: Array in rows:
		if (all or row[0] <= r.level) and not out.has(row[1]):
			out.append(row[1])
	return out


## Full bar order for a hero: its 4 abilities, then everything forms and
## unlocks can give (locked included). The client greys what is not owned.
func bar_order(e: Entity) -> Array[String]:
	var r := record_of(e)
	var out: Array[String] = []
	if r == null:
		return out
	out.assign(def_of(r).abilities)
	for ab in _grant_order(r, true):
		if not out.has(ab):
			out.append(ab)
	return out


## Level that unlocks `ability_id` for this hero (0 = not an unlock), and
## whether it is a choice option still to be picked.
func unlock_level(e: Entity, ability_id: String) -> int:
	var r := record_of(e)
	if r == null:
		return 0
	for f: Dictionary in def_of(r).forms:
		if (f["abilities"] as Array).has(ability_id):
			return f["level"]
	for u: Dictionary in def_of(r).unlocks:
		if u["ability"] == ability_id or (u["options"] as Array).has(ability_id):
			return u["level"]
	return 0


## Index of the choice unlock offering `ability_id`, or -1.
func _choice_index(r: HeroRecord, ability_id: String) -> int:
	var h := def_of(r)
	for i in h.unlocks.size():
		if h.unlocks[i]["kind"] == "choice" and (h.unlocks[i]["options"] as Array).has(ability_id):
			return i
	return -1


## Every unlock with whether it is reached, for the client's path view:
## [{"level", "kind", "name", "unlocked", ...unlock fields}], forms included.
func unlock_path(e: Entity) -> Array[Dictionary]:
	var r := record_of(e)
	var out: Array[Dictionary] = []
	if r == null:
		return out
	var h := def_of(r)
	for f: Dictionary in h.forms:
		out.append({"level": f["level"], "kind": "form", "name": f["name"], "form": f["id"], "unlocked": f["level"] <= r.level})
	for i in h.unlocks.size():
		var u: Dictionary = h.unlocks[i].duplicate()
		u["unlocked"] = u["level"] <= r.level
		u["name"] = unlock_name(u)
		u["chosen"] = r.choices.get(i, "")
		out.append(u)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	return out


## Display name of an unlock: data "name", else from what it gives.
func unlock_name(u: Dictionary) -> String:
	if not str(u.get("name", "")).is_empty():
		return u["name"]
	match u["kind"]:
		"ability":
			return world.data.abilities[u["ability"]].name
		"choice":
			return "Choose: " + " or ".join((u["options"] as Array).map(func(a: String) -> String: return world.data.abilities[a].name))
		"aura_radius":
			return "Wider aura (+%.1f)" % Fixed.to_float(u["radius_bonus"])
		"mutation_speed":
			return "Mutations %d%% faster nearby" % u["percent"]
		"item_slot":
			return "Item slot"
		"revive":
			return "Cheaper, faster revive"
	return u["kind"]


func _reached(r: HeroRecord, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u: Dictionary in def_of(r).unlocks:
		if u["kind"] == kind and u["level"] <= r.level:
			out.append(u)
	return out


## Extra radius on the hero's own aura (fixed-point).
func aura_radius_bonus(e: Entity) -> int:
	var r := record_of(e)
	var total := 0
	if r != null:
		for u in _reached(r, "aura_radius"):
			total += u["radius_bonus"]
		# Hero Aura research: flat radius in world units (milli = fixed point).
		total += world.research_sys.player_mods(r.player, "aura_radius").y
	return total


func item_slots(r: HeroRecord) -> int:
	return _reached(r, "item_slot").size()


## Abilities from forms and unlocks are owned at rank 1 (choices once picked).
func _sync_grants(e: Entity, r: HeroRecord) -> void:
	for ab in granted_abilities(e):
		if int(r.learned.get(ab, 0)) <= 0:
			r.learned[ab] = 1
		if e.ability_state != null:
			e.ability_state.levels[ab] = r.learned[ab]


## Switches the entity to the form its level calls for: type id (model,
## size, speed, attack), granted abilities. Stats are derived, so they apply
## at once. Returns the form name when it changed, else "".
func _evolve(e: Entity, r: HeroRecord) -> String:
	var target := form_type(r)
	if e.type_id == target:
		return ""
	var from := e.type_id
	e.type_id = target
	e.radius = (world.data.units[target] as GameData.UnitDef).radius
	world.abilities._derive(e)
	_sync_grants(e, r)
	var name: String = str(form_of(r).get("name", target))
	world._event("hero_transformed", {"id": e.id, "player": e.owner, "from_type": from, "to_type": target,
		"form": name, "level": r.level})
	return name


func max_hp(e: Entity) -> int:
	return stats(e).max_hp


func max_mana(e: Entity) -> int:
	return stats(e).max_mana


## Flat bonuses from level and attributes, for the combat hooks.
func bonus_damage(e: Entity) -> int:
	return stats(e).damage_bonus


func bonus_armor(e: Entity) -> int:
	return stats(e).armor_bonus


func bonus_speed(e: Entity) -> int:
	return stats(e).speed_bonus
