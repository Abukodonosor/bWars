## The Research page of a building's command card (command_card.gd): one
## button per research line the building offers (data/upgrades, the sim's
## research.gd), with the next level's cost, time and what it does; greyed
## with the reason when it cannot start; the running research shows its
## progress in the title. Back on Esc.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Hotkeys = preload("hotkeys.gd")
const CommandButton = preload("command_button.gd")

const ROMAN: Array[String] = ["I", "II", "III", "IV", "V"]


## The selected own finished building with research lines, or null.
static func building(card) -> Entity:
	for id in card.active:
		var b: Entity = card.world.get_entity(id)
		if b != null and b.kind == Entity.Kind.BUILDING and b.owner == card.local_player and not b.constructing \
				and not card.world.research_sys.lines_at(b.type_id).is_empty():
			return b
	return null


static func fill(card) -> void:
	var w = card.world
	var b := building(card)
	if b == null:
		return
	var p: Dictionary = w.research_sys.progress(b)
	var lines: Array[String] = w.research_sys.lines_at(b.type_id)
	for i in mini(lines.size(), Hotkeys.RESEARCH_KEYS.size()):
		var id := lines[i]
		var u: Dictionary = w.data.upgrades[id]
		var lv: int = w.research_sys.level_of(card.local_player, id)
		var levels: Array = u.get("levels", [])
		var done := lv >= levels.size()
		var next: Dictionary = {} if done else levels[lv]
		var why: String = "Fully researched" if done else w.research_sys.error(card.local_player, b, id)
		var title := "%s %s" % [u.get("name", id), ROMAN[mini(lv, ROMAN.size() - 1)] if not done else "(max)"]
		if not p.is_empty() and p["id"] == id:
			title += "  (researching %d%%)" % (100 * int(p["elapsed"]) / maxi(int(p["total"]), 1))
		var tip := {"title": title, "cost": next.get("cost", {}), "time": float(next.get("time", 0)),
			"lines": [str(u.get("description", "")), str(u.get("tooltip", "")),
				"Level %d of %d" % [mini(lv + 1, levels.size()), levels.size()]], "why": why}
		card._slot(i, CommandButton.Icon.MUTATE, str(u.get("name", id)).get_slice(" ", 1 if str(u.get("name", "")).begins_with("Hero") else 0),
			"research", id, Hotkeys.RESEARCH_KEYS[i], tip, why.is_empty(), card._initials(str(u.get("name", id))), why,
			next.get("cost", {}))
	card._back()
