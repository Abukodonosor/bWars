## The main base's Upgrade button (command_card.gd building page), always in
## the top-right slot (Hotkeys.BASE_UPGRADE) with a gold frame and the target
## building's icon, never hidden:
##   T1 base        "Upgrade to <T2 base>" with cost, time and unlocks; greyed
##                  with the reason (resources, no worker, busy training)
##   upgrading      "Cancel upgrade" (refunds, the base goes back to T1)
##   T2 base        the next cathedral level where data has one, else greyed
##                  "Already T2"
## The nearest workers build it in place (game_actions.base_upgrade).
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Hotkeys = preload("hotkeys.gd")
const CommandButton = preload("command_button.gd")
const UnitInfo = preload("unit_info.gd")
const Badge = preload("base_tier_badge.gd")


## The selected own main base (finished or regrowing), or null.
static func base(card) -> Entity:
	for id in card.active:
		var b: Entity = card.world.get_entity(id)
		if b != null and b.kind == Entity.Kind.BUILDING and b.owner == card.local_player \
				and (card.world.data.buildings[b.type_id] as GameData.BuildingDef).base_tier > 0:
			return b
	return null


static func fill(card) -> void:
	var b := base(card)
	if b == null:
		return
	var w = card.world
	var slot: int = Hotkeys.BASE_UPGRADE[0]
	var key: String = Hotkeys.BASE_UPGRADE[1]
	var d: GameData.BuildingDef = w.data.buildings[b.type_id]
	if b.constructing:
		if b.upgrade_hp <= 0:
			return
		var pct := 100 * b.build_progress / maxi(b.build_total, 1)
		card._slot(slot, CommandButton.Icon.STOP, "Cancel", "cancel_upgrade", str(b.id), key,
			{"title": "Cancel upgrade to %s (%d%%)" % [d.name, pct], "lines": ["The base goes back to its first level; most of the cost comes back."]},
			true, "X")
		card._buttons[slot].set_meta("gold", true)
		return
	if d.upgrades_to.is_empty():
		card._slot(slot, CommandButton.Icon.BUILD, "Tier %d" % d.base_tier, "base_upgrade", "", key,
			{"title": "Main base tier %d" % d.base_tier, "lines": ["Every tier 2 building, caste and the second hero are open."],
			"why": "Already T%d" % d.base_tier}, false, "T%d" % d.base_tier, "Already T%d" % d.base_tier)
		card._buttons[slot].set_meta("gold", true)
		return
	var up: GameData.BuildingDef = w.data.buildings[d.upgrades_to]
	var why := _why_not(card, b, up)
	var unlocks: Array[String] = Badge.unlocks(w, card.local_player) if d.base_tier < 2 else ([] as Array[String])
	card._slot(slot, CommandButton.Icon.BUILD, "Upgrade T%d" % maxi(up.base_tier, 2), "base_upgrade", up.id, key,
		{"title": "Upgrade to %s (Base T%d)" % [up.name, maxi(up.base_tier, 2)], "cost": up.cost,
		"time": UnitInfo.secs(up.build_ticks), "why": why, "lines": [UnitInfo.description(up),
		"Workers build it in place; the base cannot train meanwhile; cancel refunds.",
		("Unlocks: " + ", ".join(unlocks)) if not unlocks.is_empty() else ""]},
		why.is_empty(), "T%d" % maxi(up.base_tier, 2), why, up.cost)
	card._buttons[slot].set_meta("gold", true)


static func _why_not(card, b: Entity, up: GameData.BuildingDef) -> String:
	if not card._affordable(up.cost):
		return card.shortfall_text(up.cost)
	if not b.production.is_empty():
		return "Hall is busy training"
	for e: Entity in card.world.entities():
		if e.alive and e.owner == card.local_player and e.is_unit() and card.world.data.units[e.type_id].has_tag("builder"):
			return ""
	return "Needs a worker"
