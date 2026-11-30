## Command card pages for command_card.gd: a unit's main card, the Build
## and Mutate pages (evolution steps and fusions), a building's card
## (training, mutations, the base Upgrade, Research, rally) and the role line
## of building tooltips.
extends RefCounted

const BaseUpgrade = preload("base_upgrade_slot.gd")
const HeroPage = preload("hero_page.gd")
const CommandCard = preload("res://scripts/ui/command_card.gd")
const ResearchPage = preload("research_page.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Orders = preload("res://scripts/orders.gd")
const CommandButton = preload("command_button.gd")
const Hotkeys = preload("hotkeys.gd")
const UnitInfo = preload("unit_info.gd")
const EvolutionLogic = preload("evolution_logic.gd")
const FusionLogic = preload("fusion_logic.gd")
const BuildMenu = preload("build_menu.gd")

var cc: CommandCard


func _init(owner_: CommandCard) -> void:
	cc = owner_


func _fill_unit_page(units: Array[int]) -> void:
	var can_gather := false
	var can_attack := false
	var burrowers := 0
	var burrowed := 0
	for id in units:
		var e := cc.world.get_entity(id)
		var d: GameData.UnitDef = cc.world.data.units[e.type_id]
		can_gather = can_gather or d.gather_amount > 0
		can_attack = can_attack or d.attack_damage > 0
		if d.has_tag(GameData.TAG_BURROW):
			burrowers += 1
			if e.burrowed:
				burrowed += 1
	var movable := not Orders.own_units(cc.world, cc.local_player, cc.selected).is_empty()
	if not Orders.own_pupae(cc.world, cc.local_player, units).is_empty():
		cc._order("cancel_cocoon", CommandButton.Icon.STOP, "Cancel Cocoon",
			["Tear the cocoon open: the larva comes back out and the cocoon cost is refunded."], true)
	cc._order("move", CommandButton.Icon.MOVE, "Move", ["Order units to a point.", "Shift+click queues waypoints."], movable)
	cc._order("stop", CommandButton.Icon.STOP, "Stop", ["Cancel current and queued orders. (X also works)"], movable)
	cc._order("hold", CommandButton.Icon.HOLD, "Hold Position", ["Stay on the spot and fight only enemies in reach."], movable)
	cc._order("attack", CommandButton.Icon.ATTACK, "Attack",
		["Then left-click an enemy to attack it, or the ground to attack-move: walk there fighting everything on the way."],
		movable and can_attack, "This unit cannot attack")
	cc._order("surround", CommandButton.Icon.ATTACK, "Surround", ["Ring the enemy under the cursor (or the nearest one): melee at contact, ranged behind.",
		"A ringed enemy cannot move. Also Ctrl+right-click an enemy."], movable and can_attack, "This unit cannot attack")
	cc._order("follow", CommandButton.Icon.MOVE, "Follow", ["Then left-click a unit: keep walking after it.",
		"Shortcut: double right-click a unit."], movable)
	cc._order("force_attack", CommandButton.Icon.ATTACK, "Force Attack", ["Then left-click any unit or building, "
		+ "your own too (Ctrl+A; also A then click, or Ctrl+right-click your own)."], movable and can_attack,
		"This unit cannot attack")
	cc._order("patrol", CommandButton.Icon.PATROL, "Patrol", ["Walk back and forth to a point, fighting on the way.",
		"Shift adds more waypoints."], movable)
	if not cc._any_hero(units):
		if can_gather:
			cc._order("gather", CommandButton.Icon.GATHER, "Gather", ["Harvest food or minerals and carry them to the nearest drop-off.",
				"Shortcut: right-click a resource node."], movable)
		var buildable := cc._buildable()
		if not buildable.is_empty():
			cc._order("build_page", CommandButton.Icon.BUILD, "Build", ["Open the build menu and place a new building."], true)
		var options := EvolutionLogic.options(cc.world, cc.local_player, cc.active, cc.species)
		if not options.is_empty():
			var ready := options.any(func(o: Dictionary) -> bool: return o["ready"])
			cc._order("mutate_page", CommandButton.Icon.MUTATE, "Evolve", ["Pick an evolution, then click the building:",
				"the unit walks in and comes out evolved (workers and fighters alike).",
				"Shortcut: right-click a mutation building.", "Ready to evolve now." if ready else ""], true)
		elif burrowers > 0:
			var down := burrowed < burrowers
			cc._order("burrow" if down else "unburrow", CommandButton.Icon.BURROW, "Burrow" if down else "Unburrow",
				["Go underground: hidden and safe, but cannot move or attack."] if down else ["Surface again."], true)


func _fill_build_page() -> void:
	BuildMenu.fill(cc, cc._build_tab)


func _fill_mutate_page() -> void:
	# T opens the Evolution Tree from this page (T then T from the main card).
	var used: Array = ["Esc", Hotkeys.EVOLUTION_TREE]
	var i := 0
	for opt in EvolutionLogic.options(cc.world, cc.local_player, cc.active, cc.species):
		# A fork building on a first visit: one button per element to pick.
		var picks: Array = [""]
		if (opt["aspects"] as Array).size() > 1 and _first_visit(opt):
			picks = opt["aspects"]
		for pick: String in picks:
			if i >= CommandCard.SLOTS - 2:
				break
			var label: String = opt["short"] if pick.is_empty() else "%s %s" % [cc.world.data.aspects[pick].name, opt["short"]]
			var key := Hotkeys.pick({}, "", label, used)
			used.append(key)
			_evolve_slot(i, opt, key, pick)
			i += 1
	cc._slot(CommandCard.SLOTS - 2, CommandButton.Icon.MUTATE, "Tree", "evolution_tree", "", Hotkeys.EVOLUTION_TREE,
		{"title": "Evolution Tree", "lines": ["Every evolution of your faction: paths, buildings, elements, the super form."]}, true)
	cc._back()


func _first_visit(opt: Dictionary) -> bool:
	for id in cc.active:
		var e := cc.world.get_entity(id)
		if e != null and e.type_id == opt["from_type"]:
			return e.evolution == null or not e.evolution.visited.has(opt["building"])
	return true


## One Evolve button: arg "mutation_id" or "mutation_id@aspect" (a fork pick).
func _evolve_slot(cell: int, opt: Dictionary, key: String, aspect: String) -> void:
	var from_def: GameData.UnitDef = cc.world.data.units[opt["from_type"]]
	var to_def: GameData.UnitDef = cc.world.data.units[opt["to_type"]]
	var lines: Array = ["%s%s in the %s" % [from_def.name, "" if opt["count"] <= 1 else " x%d" % opt["count"], opt["building_name"]]]
	if opt["to_type"] != opt["from_type"]:
		lines.append_array([UnitInfo.description(to_def), "Change: " + UnitInfo.diff_line(from_def, to_def)])
	lines.insert(0, opt["needs"] if not String(opt["needs"]).is_empty() else FusionLogic.needs_label(cc.world.data, opt["mutation"]))
	if not String(opt["needs"]).is_empty():
		var short := FusionLogic.missing_for(cc.world, cc.local_player, cc.active, opt["mutation"])
		if not short.is_empty():
			lines.append(short + " (the others wait inside)")
	var gains: Array[String] = []
	for t: String in opt["traits"]:
		gains.append(cc.world.data.traits[t].name)
	if not gains.is_empty():
		lines.append("Gains: " + ", ".join(gains))
	if not aspect.is_empty():
		lines.append("Element: %s" % cc.world.data.aspects[aspect].name)
		lines.append_array(EvolutionLogic.matchup_lines(cc.world.data, aspect))
	elif (opt["aspects"] as Array).size() == 1:
		lines.append("Element: %s" % cc.world.data.aspects[opt["aspects"][0]].name)
	for row: Dictionary in opt["rows"]:
		lines.append("%s %d/%d%s" % [row["label"], row["have"], row["need"], "  ✓" if row["done"] else ""])
	var why: String = opt["why"]
	var title: String = opt["title"] + ("" if aspect.is_empty() else " (%s)" % cc.world.data.aspects[aspect].name)
	cc._slot(cell, CommandButton.Icon.UNIT, cc._short(opt["short"]) if aspect.is_empty() else cc._short(cc.world.data.aspects[aspect].name),
		"mutate", opt["id"] + ("" if aspect.is_empty() else "@" + aspect), key,
		{"title": title, "cost": opt["cost"], "supply": to_def.supply - from_def.supply,
		"time": UnitInfo.secs(opt["ticks"]), "lines": lines, "why": why},
		why.is_empty(), cc._initials(opt["short"]), why, opt["cost"])


## A selected building: what it trains (W E R ...), then the mutations it
## offers (pressing one sends the nearest suitable worker in).
func _fill_building_page() -> void:
	var keys := Hotkeys.PRODUCTION_KEYS
	var i := 0
	var hero_base := HeroPage.base(cc) != null
	var base_card := BaseUpgrade.base(cc) != null
	for unit_id in Orders.trainable(cc.world, cc.local_player, cc.active):
		if i >= keys.size():
			break
		# A main base keeps its heroes on the Summon Hero page.
		if hero_base and cc.world.data.heroes.has(unit_id):
			continue
		if base_card and i == Hotkeys.BASE_UPGRADE[0]:
			i += 1
		var d: GameData.UnitDef = cc.world.data.units[unit_id]
		var supply_ok := cc.world.has_supply_for(cc.local_player, d.supply)
		var why := cc.shortfall_text(d.cost) if not cc._affordable(d.cost) else ("" if supply_ok else CommandCard.SUPPLY_FULL)
		var tip := {"title": "Train %s" % d.name, "cost": d.cost, "supply": d.supply, "time": UnitInfo.secs(d.build_ticks),
			"lines": [UnitInfo.description(d), UnitInfo.tooltip_line(d), UnitInfo.stats_line(d)], "why": why}
		var hero = cc.world.data.heroes.get(unit_id)
		if hero != null:
			# Hero house: what the hero is for, and its three key spells.
			tip["role"] = hero.role
			tip["role_text"] = hero.role_text
			tip["ability_icons"] = hero.abilities.slice(0, 3)
		cc._slot(i, CommandButton.Icon.UNIT, cc._short(d.name), "train", unit_id, keys[i], tip,
			why.is_empty(), cc._initials(d.name), why, d.cost)
		cc._buttons[i].set_meta("role", hero.role if hero != null else "")
		i += 1
	for id in cc.active:
		var b := cc.world.get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != cc.local_player or b.constructing:
			continue
		for m: GameData.MutationDef in cc.world.data.mutations_for_building(b.type_id):
			if i >= keys.size() or not cc.world.data.available_to_species(m.id, cc.species):
				continue
			var affordable := cc._affordable(m.cost)
			_mutation_slot(i, m, "building_mutate", keys[i], _mutation_why(m, true, affordable))
			i += 1
		break
	BaseUpgrade.fill(cc)
	if hero_base:
		cc._slot(Hotkeys.SUMMON_HERO[0], CommandButton.Icon.UNIT, "Heroes", "hero_page", "", Hotkeys.SUMMON_HERO[1],
			{"title": "Summon Hero", "lines": ["The first hero comes straight from the main base: role, cost and key spells."]},
			true, "H")
	if ResearchPage.building(cc) != null:
		cc._slot(Hotkeys.RESEARCH[0], CommandButton.Icon.MUTATE, "Research", "research_page", "", Hotkeys.RESEARCH[1],
			{"title": "Research", "lines": ["Upgrades this building researches: costs, time and what each level gives."]}, true)
	if i > 0:
		cc._slot(Hotkeys.RALLY[0], CommandButton.Icon.MOVE, "Rally", "rally", "", Hotkeys.RALLY[1],
			{"title": "Set Rally Point", "lines": ["Then click where new units should go; Shift+click adds more waypoints.",
			"On a resource node new workers gather there; on one of your units they follow it.",
			"Right-click with the building selected does the same."]}, true)
		cc._slot(Hotkeys.RALLY_ATTACK[0], CommandButton.Icon.ATTACK, "Rally Atk", "rally_attack", "", Hotkeys.RALLY_ATTACK[1],
			{"title": "Rally (attack-move)", "lines": ["New units attack-move along the route: they fight what they meet."]}, true)
		var has_route := false
		for id in cc.active:
			var b := cc.world.get_entity(id)
			has_route = has_route or (b != null and b.kind == Entity.Kind.BUILDING and not b.rally_queue.is_empty())
		if has_route:
			cc._slot(Hotkeys.CLEAR_RALLY[0], CommandButton.Icon.STOP, "Clear", "clear_rally", "", Hotkeys.CLEAR_RALLY[1],
				{"title": "Clear Rally Route", "lines": ["New units stay at the building. (Ctrl+Y does the same.)"]}, true)


func _mutation_slot(cell: int, m: GameData.MutationDef, action: String, key: String, why: String) -> void:
	var from_def: GameData.UnitDef = cc.world.data.units[m.from_unit]
	var to_def: GameData.UnitDef = cc.world.data.units[m.to_unit]
	var lines: Array = ["%s → %s in the %s" % [from_def.name, to_def.name, cc.world.data.buildings[m.building].name],
		UnitInfo.description(to_def), UnitInfo.tooltip_line(to_def), "Change: " + UnitInfo.diff_line(from_def, to_def),
		UnitInfo.stats_line(to_def)]
	lines.insert(0, FusionLogic.needs_label(cc.world.data, m))
	if action == "building_mutate" and m.is_fusion():
		lines.append("Select those units and right-click this building to feed them in.")
	elif action == "building_mutate":
		lines.append("Sends the nearest %s in (or right-click here with units selected)." % from_def.name)
	cc._slot(cell, CommandButton.Icon.UNIT, cc._short(to_def.name), action, m.id, key,
		{"title": "Mutate into %s" % to_def.name, "cost": m.cost, "supply": to_def.supply - from_def.supply,
		"time": UnitInfo.secs(m.ticks), "lines": lines, "why": why},
		why.is_empty(), cc._initials(to_def.name), why, m.cost)


func _mutation_why(m: GameData.MutationDef, available: bool, affordable: bool) -> String:
	var extra: int = cc.world.data.units[m.to_unit].supply - cc.world.data.units[m.from_unit].supply
	if not available:
		return "Requires a finished %s" % cc.world.data.buildings[m.building].name
	if not affordable:
		return cc.shortfall_text(m.cost)
	if not cc.world.has_supply_for(cc.local_player, extra):
		return CommandCard.SUPPLY_FULL
	return ""


## The main base's Upgrade button: cost, time and what tier 2 unlocks; the
## nearest workers build it in place (game_actions.base_upgrade).
func _role_text(b: GameData.BuildingDef) -> String:
	var parts: Array[String] = []
	if b.is_dropoff():
		parts.append("Resource drop-off")
	if not b.income.is_empty():
		parts.append("Income: %s per minute" % cc.cost_text(b.income))
	if b.supply > 0:
		parts.append("Supply +%d" % b.supply)
	var muts := cc.world.data.mutations_for_building(b.id)
	if not muts.is_empty():
		parts.append("Mutates: " + ", ".join(muts.map(func(m: GameData.MutationDef) -> String:
			return "%s → %s" % [_mutation_from(m), _mutation_to(m)])))
	if b.has_tag("upgrade"):
		parts.append("Unlocks upgrades")
	if b.is_tunnel():
		parts.append("Tunnel entrance (%ds trip)" % roundi(UnitInfo.secs(b.tunnel_travel_ticks)))
	var trains := b.produces.filter(func(u: String) -> bool: return cc.world.data.units.has(u))
	if not trains.is_empty():
		parts.append("Trains: " + ", ".join(trains.map(func(u: String) -> String: return cc.world.data.units[u].name)))
	return "  ·  ".join(parts)


## Display name of a unit id; an input "match" may be a tag (worker,
## fighter), so an unknown id falls back to the id itself, readable.
func _unit_name(id: String) -> String:
	var u: GameData.UnitDef = cc.world.data.units.get(id)
	return u.name if u != null else id.replace("_", " ").capitalize()


## What goes in: a fusion has no from_unit, only its inputs
## ("2× Armoured Tick + Louse").
func _mutation_from(m: GameData.MutationDef) -> String:
	if not m.from_unit.is_empty() and not m.is_fusion():
		return _unit_name(m.from_unit)
	var names: Array[String] = []
	for i: Dictionary in m.inputs:
		var n := int(i.get("count", 1))
		names.append(("%d× " % n if n > 1 else "") + _unit_name(str(i.get("match", ""))))
	return " + ".join(names) if not names.is_empty() else "?"


## What comes out: to_unit, else the first output, else the unit itself
## (an infusion keeps its type).
func _mutation_to(m: GameData.MutationDef) -> String:
	if not m.to_unit.is_empty():
		return _unit_name(m.to_unit)
	if not m.outputs.is_empty():
		return _unit_name(str(m.outputs[0].get("unit", "")))
	return _mutation_from(m)
