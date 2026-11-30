## The worker's Build page in five role tabs (Supply, Economy, Army, Tech,
## Defense), each with its role glyph and a one-line purpose
## (build_tabs_bar.gd shows them as icon tabs above the card; the card's
## tab slot steps to the next one that has buildings). Roles and colours
## come from building_roles.gd. Locked buildings stay listed, greyed, with
## what they require. Tab switches tabs, Esc backs out. Clicking a
## button and pressing its key run the same action (game_actions.gd
## enter_build_place), so the ghost appears under the cursor either way.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const CommandButton = preload("command_button.gd")
const Hotkeys = preload("hotkeys.gd")
const UnitInfo = preload("unit_info.gd")

const BuildingRoles = preload("building_roles.gd")

const TABS := ["Supply", "Economy", "Army", "Tech", "Defense"]
## Glyph (building_roles.gd key) and purpose line of each tab.
const TAB_ROLES := ["supply", "minerals", "production", "tech", "defense"]
const PURPOSES := ["Raise your supply cap so you can keep training units.",
	"Your base, drop-offs and income: more workers, more resources.",
	"Train and evolve your army: production, mutation chambers, hero altars.",
	"Upgrades and research that make every unit stronger.",
	"Towers and walls that hold your base while the army is away."]
const ROLE_TAB := {"supply": 0, "base": 1, "food": 1, "minerals": 1, "production": 2, "mutation": 2,
	"hero": 2, "tech": 3, "defense": 4, "": 3}
## Slots 0..9 hold buildings; 10 switches tab; 11 is Back.
const TAB_SLOT := [10, "Tab"]
const PER_TAB := 10


static func tab_of(b: GameData.BuildingDef, data: GameData = null) -> int:
	return ROLE_TAB.get(BuildingRoles.role_of(data, b), 3)


## Buildings on `tab`, in the data's tier order.
static func on_tab(all: Array[GameData.BuildingDef], tab: int, data: GameData = null) -> Array[GameData.BuildingDef]:
	var out: Array[GameData.BuildingDef] = []
	for b in all:
		if tab_of(b, data) == tab:
			out.append(b)
	return out


## Fills `card` (command_card.gd) with tab `tab` of the build page.
static func fill(card, tab: int) -> void:
	var all: Array[GameData.BuildingDef] = card._buildable()
	var used: Array = ["Esc", TAB_SLOT[1]]
	var i := 0
	var data: GameData = card.world.data
	if on_tab(all, tab, data).is_empty():
		tab = next_tab(all, tab, data)
		card._build_tab = tab
	for b in on_tab(all, tab, data):
		if i >= PER_TAB:
			break
		var key := Hotkeys.pick(Hotkeys.BUILD, b.id, b.name, used)
		used.append(key)
		var why := _why_not(card, b)
		card._slot(i, CommandButton.Icon.STRUCTURE, card._short(b.name), "build", b.id, key,
			tip(card, b, why), why.is_empty(), card._initials(b.name), why, b.cost)
		i += 1
	var other := next_tab(all, tab, data)
	if other != tab:
		var count := on_tab(all, other, data).size()
		card._slot(TAB_SLOT[0], CommandButton.Icon.BUILD, TABS[other], "build_tab", str(other), TAB_SLOT[1],
			{"title": "%s buildings (%d)" % [TABS[other], count], "lines": [PURPOSES[other]], "legend": true}, true)
	card._back()


## The next tab after `tab` that has buildings (wraps; `tab` if none).
static func next_tab(all: Array[GameData.BuildingDef], tab: int, data: GameData = null) -> int:
	for k in range(1, TABS.size()):
		var t := (tab + k) % TABS.size()
		if not on_tab(all, t, data).is_empty():
			return t
	return tab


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
	var rk := BuildingRoles.role_of(card.world.data, b)
	if not rk.is_empty():
		lines.append("Role: %s" % BuildingRoles.NAMES.get(rk, rk.capitalize()))
	lines.append(UnitInfo.description(b))
	lines.append(card._role_text(b))
	lines.append("Workers: %d needed%s" % [b.workers_required,
		", up to %d speed it up" % b.workers_max if b.workers_max > b.workers_required else ""])
	lines.append("HP %d  ·  Armor %d" % [b.hp, b.armor])
	if not b.requires.is_empty():
		lines.append("Requires: " + ", ".join(b.requires.map(func(r: String) -> String:
			return card.world.data.buildings[r].name if card.world.data.buildings.has(r) else r)))
	# role / dropoff / gives draw the button's tag and badges (res_badges.gd);
	# legend puts the resource colour key at the foot of the tooltip.
	return {"title": b.name, "cost": b.cost, "time": UnitInfo.secs(b.build_ticks), "lines": lines, "why": why,
		"role": b.role, "role_key": BuildingRoles.role_of(card.world.data, b), "dropoff": b.is_dropoff(),
		"gives": b.supply, "legend": true}
