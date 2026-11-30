## The worker's Build page, split WC3-style into two role tabs so every
## buildable building fits: Basic (base, supply, economy, defense, utility)
## and Advanced (mutation, upgrade). Each kind of building has the same slot
## and key on every race (build_slots.gd, docs/BUILD_SLOTS.md); race-unique
## ones fill the unique slots. Locked buildings stay listed, greyed,
## with what they require. Tab switches tabs, Esc backs out. Clicking a
## button and pressing its key run the same action (game_actions.gd
## enter_build_place), so the ghost appears under the cursor either way.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const CommandButton = preload("command_button.gd")
const Hotkeys = preload("hotkeys.gd")
const UnitInfo = preload("unit_info.gd")
const BuildingRoles = preload("building_roles.gd")
const CardTags = preload("card_tags.gd")
const BuildingPurpose = preload("building_purpose.gd")

const BuildSlots = preload("build_slots.gd")

const TABS := ["Basic", "Advanced"]
## Slots 0..9 hold buildings; 10 switches tab; 11 is Back.
const TAB_SLOT := [10, "Tab"]
const PER_TAB := 10


static func tab_of(b: GameData.BuildingDef) -> int:
	return BuildSlots.page_of(b)


## Buildings on `tab`, in data order (their slots come from build_slots.gd).
static func on_tab(all: Array[GameData.BuildingDef], tab: int) -> Array[GameData.BuildingDef]:
	var out: Array[GameData.BuildingDef] = []
	for b in all:
		if tab_of(b) == tab:
			out.append(b)
	return out


## Fills `card` (command_card.gd) with tab `tab` of the build page: every
## building in its slot and on its key from build_slots.gd, the same slot
## and key for the same kind of building on every race.
static func fill(card, tab: int) -> void:
	var all: Array[GameData.BuildingDef] = card._buildable()
	var plan := BuildSlots.layout(all)
	var row: Array = plan["pages"][tab]
	for i in PER_TAB:
		var b: GameData.BuildingDef = row[i]
		if b == null:
			continue
		var why := _why_not(card, b)
		card._slot(i, CommandButton.Icon.STRUCTURE, card._short(b.name), "build", b.id, plan["keys"][b.id],
			tip(card, b, why), why.is_empty(), card._initials(b.name), why, b.cost)
	var other := 1 - tab
	var count := on_tab(all, other).size()
	if count > 0:
		card._slot(TAB_SLOT[0], CommandButton.Icon.BUILD, TABS[other], "build_tab", str(other), TAB_SLOT[1],
			{"title": "%s buildings (%d)" % [TABS[other], count],
			"lines": ["Advanced: mutation chambers and upgrade spires." if other == 1
				else "Basic: base, supply, economy, defense and utility buildings."], "legend": true}, true)
	card._back()


static func _why_not(card, b: GameData.BuildingDef) -> String:
	var missing: Array = card.world.missing_requirements(card.local_player, b.id)
	if not missing.is_empty():
		return "Requires %s" % ", ".join(missing.map(func(m: String) -> String:
			return card.world.requirement_name(m)))
	if not card._affordable(b.cost):
		return card.shortfall_text(b.cost)
	return ""


## Rich tooltip for a building (tooltip.gd format): role, description,
## cost, time, workers, what it produces, requirements.
static func tip(card, b: GameData.BuildingDef, why: String) -> Dictionary:
	var lines: Array = []
	# The role in full, as the tag on the button reads it (card_tags.gd).
	lines.append("Role: %s" % CardTags.full(CardTags.building(card.world.data, b)))
	# What it does and unlocks, in one sentence (building_purpose.gd); the
	# role colour stays on the button frame (building_roles.gd).
	var rk := BuildingRoles.role_of(card.world.data, b)
	lines.append(BuildingPurpose.sentence(card.world.data, b))
	lines.append(UnitInfo.description(b))
	lines.append("Workers: %d needed%s" % [b.workers_required,
		", up to %d speed it up" % b.workers_max if b.workers_max > b.workers_required else ""])
	lines.append("HP %d  ·  Armor %d" % [b.hp, b.armor])
	if not b.requires.is_empty():
		lines.append("Requires: " + ", ".join(b.requires.map(func(r: String) -> String:
			return card.world.data.buildings[r].name if card.world.data.buildings.has(r) else r)))
	# role / dropoff / gives draw the button's tag and badges (res_badges.gd);
	# legend puts the resource colour key at the foot of the tooltip.
	return {"title": b.name, "cost": b.cost, "time": UnitInfo.secs(b.build_ticks), "lines": lines, "why": why,
		"role": b.role, "role_key": rk, "dropoff": b.is_dropoff(), "gives": b.supply, "legend": true}
