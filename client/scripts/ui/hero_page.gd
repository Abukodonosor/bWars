## The Summon Hero page of a main base's command card (command_card.gd): the
## first hero comes straight from the base (the hero building stays for the
## second, revives and hero research). One button per hero with its role
## badge, role line, cost, summon time and key spells; greyed with the reason
## when it cannot be summoned now. Back on Esc.
extends RefCounted

const MovementGlyph = preload("res://scripts/ui/beginner/movement_glyph.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Hotkeys = preload("hotkeys.gd")
const CommandButton = preload("command_button.gd")
const UnitInfo = preload("unit_info.gd")


## The selected own finished main base that summons heroes, or null.
static func base(card) -> Entity:
	for id in card.active:
		var b: Entity = card.world.get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != card.local_player or b.constructing:
			continue
		var d: GameData.BuildingDef = card.world.data.buildings[b.type_id]
		if d.base_tier > 0 and d.produces.any(func(u: String) -> bool: return card.world.data.heroes.has(u)):
			return b
	return null


static func fill(card) -> void:
	var b := base(card)
	if b == null:
		return
	var choices: Array[Dictionary] = card.world.heroes.hero_choices(b, card.local_player)
	for i in mini(choices.size(), Hotkeys.RESEARCH_KEYS.size()):
		var c: Dictionary = choices[i]
		var d: GameData.UnitDef = card.world.data.units[c["hero"]]
		var h = card.world.data.heroes[c["hero"]]
		var why: String = str(c["reason"]).capitalize() if not c["available"] else ""
		var tip := {"title": "Summon %s" % d.name, "cost": d.cost, "supply": d.supply, "time": UnitInfo.secs(d.build_ticks),
			"lines": [UnitInfo.description(d), "Your first hero comes from the main base; the second needs base tier 2 and the hero building."],
			"why": why, "role": h.role, "role_text": h.role_text, "ability_icons": h.abilities.slice(0, 3)}
		# Wing / mole glyph beside the role badge (movement_glyph.gd).
		var mv := MovementGlyph.kind_of(d)
		if not mv.is_empty():
			tip["lines"].append(MovementGlyph.tip_text(mv))
		card._slot(i, CommandButton.Icon.UNIT, card._short(d.name), "train", c["hero"], Hotkeys.RESEARCH_KEYS[i], tip,
			why.is_empty(), card._initials(d.name), why, d.cost)
		card._buttons[i].set_meta("role", h.role)
		card._buttons[i].set_meta("movement", mv)
	card._back()
