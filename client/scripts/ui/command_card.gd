## WC3-style command card: a fixed 4x3 grid where an order always sits in
## the same slot with the same key (hotkeys.gd holds the table). Pages:
##   main      unit orders (heroes: no gather / build / mutate)
##   build     buildings the active builder can place
##   mutate    mutations the selection can start
##   building  trains (W E R ...) and the mutations a building offers
## Spells are not here: they sit in the centre panel beside the stats
## (ability_bar.gd), and their hotkeys work from there.
## It works on the selection's active subgroup (Tab), emits actions, and the
## game turns them into Commands or targeting/placement modes.
extends GridContainer

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Orders = preload("res://scripts/orders.gd")
const CommandButton = preload("command_button.gd")
const Hotkeys = preload("hotkeys.gd")
const UnitInfo = preload("unit_info.gd")

## action: move | stop | hold | attack | patrol | gather | mutate(arg=mutation id) |
## build(arg=building type) | train(arg=unit type) | burrow | unburrow |
## learn(arg=ability id) | building_mutate(arg=mutation id: send a worker in)
signal action_pressed(action: String, arg: String)
## A disabled slot was pressed (hotkey or click); `reason` says why, e.g.
## "Not enough minerals", for the red notification line.
signal denied(reason: String)

const SLOTS := 12
const SUPPLY_FULL := "Supply is full: build more houses"

var world: World
var local_player := 0
var species := ""
## Whole selection (shared orders) and the active subgroup (type buttons).
var selected: Array[int] = []
var active: Array[int] = []

var _page := "main"
## Action of the button whose mode is armed (input_mode.gd): drawn lit.
var active_action := ""
var _buttons: Array[CommandButton] = []


func _ready() -> void:
	columns = 4
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)
	for i in SLOTS:
		var b := CommandButton.new()
		b.name = "Slot%d" % i
		b.pressed.connect(_on_slot_pressed.bind(b))
		# Disabled buttons emit no `pressed`, but a click should still say why.
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if b.disabled and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_deny(b))
		add_child(b)
		_buttons.append(b)
	refresh()


func page() -> String:
	return _page


func show_main_page() -> void:
	_page = "main"
	refresh()


## Every visible slot as {"slot", "key", "action", "arg"}: what the player
## can press now (tests check keys are unique per card).
func visible_keys() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in SLOTS:
		var b := _buttons[i]
		if b.visible and not b.hotkey.is_empty() and (not b.action.is_empty() or b.icon_kind != CommandButton.Icon.NONE):
			out.append({"slot": i, "key": b.hotkey, "action": b.action, "arg": b.arg})
	return out


## Rebuilds the slots for the current selection, resources and supply.
func refresh() -> void:
	for b in _buttons:
		b.clear_slot()
	if world == null:
		return
	var units := Orders.own_units(world, local_player, selected, true)
	if units.is_empty():
		_page = "main"
		_fill_building_page()
		return
	match _page:
		"build":
			_fill_build_page()
		"mutate":
			_fill_mutate_page()
		_:
			_fill_unit_page(units)


## Returns true when the key was a command card hotkey.
func handle_hotkey(keycode: Key) -> bool:
	if keycode == KEY_ESCAPE and _page != "main":
		show_main_page()
		return true
	var key := OS.get_keycode_string(keycode)
	key = Hotkeys.ALIASES.get(key, key)
	for b in _buttons:
		if b.hotkey == key and b.visible and not b.action.is_empty():
			if b.disabled:
				_deny(b)
			else:
				_on_slot_pressed(b)
			return true
	return false


# --- Pages ---

func _fill_unit_page(units: Array[int]) -> void:
	var can_gather := false
	var can_attack := false
	var burrowers := 0
	var burrowed := 0
	for id in units:
		var e := world.get_entity(id)
		var d: GameData.UnitDef = world.data.units[e.type_id]
		can_gather = can_gather or d.gather_amount > 0
		can_attack = can_attack or d.attack_damage > 0
		if d.has_tag(GameData.TAG_BURROW):
			burrowers += 1
			if e.burrowed:
				burrowed += 1
	var movable := not Orders.own_units(world, local_player, selected).is_empty()
	_order("move", CommandButton.Icon.MOVE, "Move", ["Order units to a point.", "Shift+click queues waypoints."], movable)
	_order("stop", CommandButton.Icon.STOP, "Stop", ["Cancel current and queued orders. (X also works)"], movable)
	_order("hold", CommandButton.Icon.HOLD, "Hold Position", ["Stay on the spot and fight only enemies in reach."], movable)
	_order("attack", CommandButton.Icon.ATTACK, "Attack",
		["Then left-click an enemy to attack it, or the ground to attack-move: walk there fighting everything on the way."],
		movable and can_attack, "This unit cannot attack")
	_order("patrol", CommandButton.Icon.PATROL, "Patrol", ["Walk back and forth to a point, fighting on the way.",
		"Shift adds more waypoints."], movable)
	if not _any_hero(units):
		if can_gather:
			_order("gather", CommandButton.Icon.GATHER, "Gather", ["Harvest food or minerals and carry them to the nearest drop-off.",
				"Shortcut: right-click a resource node."], movable)
		var buildable := _buildable()
		if not buildable.is_empty():
			_order("build_page", CommandButton.Icon.BUILD, "Build", ["Open the build menu and place a new building."], true)
		var options := Orders.mutation_options(world, local_player, active, species)
		if not options.is_empty():
			_order("mutate_page", CommandButton.Icon.MUTATE, "Mutate", ["Pick a mutation, then click the building:",
				"the worker walks in and comes out as the new unit.", "Shortcut: right-click a mutation building."], true)
		elif burrowers > 0:
			var down := burrowed < burrowers
			_order("burrow" if down else "unburrow", CommandButton.Icon.BURROW, "Burrow" if down else "Unburrow",
				["Go underground: hidden and safe, but cannot move or attack."] if down else ["Surface again."], true)





func _fill_build_page() -> void:
	var used: Array = ["Esc"]
	var i := 0
	for b in _buildable():
		if i >= SLOTS - 1:
			break
		var key := Hotkeys.pick(Hotkeys.BUILD, b.id, b.name, used)
		used.append(key)
		var missing := world.missing_requirements(local_player, b.id)
		var why := ""
		if not missing.is_empty():
			why = "Requires %s" % ", ".join(missing.map(func(m: String) -> String: return world.data.buildings[m].name))
		elif not _affordable(b.cost):
			why = shortfall_text(b.cost)
		var lines: Array = [UnitInfo.description(b), _role_text(b)]
		if b.workers_required > 1:
			lines.append("Needs %d workers to build (up to %d speed it up)." % [b.workers_required, b.workers_max])
		_slot(i, CommandButton.Icon.STRUCTURE, _short(b.name), "build", b.id, key,
			{"title": b.name, "cost": b.cost, "time": UnitInfo.secs(b.build_ticks), "lines": lines, "why": why},
			why.is_empty(), _initials(b.name), why, b.cost)
		i += 1
	_back()


func _fill_mutate_page() -> void:
	var used: Array = ["Esc"]
	var i := 0
	for opt in Orders.mutation_options(world, local_player, active, species):
		if i >= SLOTS - 1:
			break
		var m: GameData.MutationDef = opt["mutation"]
		var why := _mutation_why(m, opt["available"], opt["affordable"])
		var key := Hotkeys.pick({}, "", world.data.units[m.to_unit].name, used)
		used.append(key)
		_mutation_slot(i, m, "mutate", key, why)
		i += 1
	_back()


## A selected building: what it trains (W E R ...), then the mutations it
## offers (pressing one sends the nearest suitable worker in).
func _fill_building_page() -> void:
	var keys := Hotkeys.PRODUCTION_KEYS
	var i := 0
	for unit_id in Orders.trainable(world, local_player, active):
		if i >= keys.size():
			break
		var d: GameData.UnitDef = world.data.units[unit_id]
		var supply_ok := world.has_supply_for(local_player, d.supply)
		var why := shortfall_text(d.cost) if not _affordable(d.cost) else ("" if supply_ok else SUPPLY_FULL)
		_slot(i, CommandButton.Icon.UNIT, _short(d.name), "train", unit_id, keys[i],
			{"title": "Train %s" % d.name, "cost": d.cost, "supply": d.supply, "time": UnitInfo.secs(d.build_ticks),
			"lines": [UnitInfo.description(d), UnitInfo.tooltip_line(d), UnitInfo.stats_line(d)], "why": why},
			why.is_empty(), _initials(d.name), why, d.cost)
		i += 1
	for id in active:
		var b := world.get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != local_player or b.constructing:
			continue
		for m: GameData.MutationDef in world.data.mutations_for_building(b.type_id):
			if i >= keys.size() or not world.data.available_to_species(m.id, species):
				continue
			var affordable := _affordable(m.cost)
			_mutation_slot(i, m, "building_mutate", keys[i], _mutation_why(m, true, affordable))
			i += 1
		break
	if i > 0:
		_slot(Hotkeys.RALLY[0], CommandButton.Icon.MOVE, "Rally", "rally", "", Hotkeys.RALLY[1],
			{"title": "Set Rally Point", "lines": ["Then click where new units should go; Shift+click adds more waypoints.",
			"On a resource node new workers gather there; on one of your units they follow it.",
			"Right-click with the building selected does the same."]}, true)
		_slot(Hotkeys.RALLY_ATTACK[0], CommandButton.Icon.ATTACK, "Rally Atk", "rally_attack", "", Hotkeys.RALLY_ATTACK[1],
			{"title": "Rally (attack-move)", "lines": ["New units attack-move along the route: they fight what they meet."]}, true)
		var has_route := false
		for id in active:
			var b := world.get_entity(id)
			has_route = has_route or (b != null and b.kind == Entity.Kind.BUILDING and not b.rally_queue.is_empty())
		if has_route:
			_slot(Hotkeys.CLEAR_RALLY[0], CommandButton.Icon.STOP, "Clear", "clear_rally", "", Hotkeys.CLEAR_RALLY[1],
				{"title": "Clear Rally Route", "lines": ["New units stay at the building. (Ctrl+Y does the same.)"]}, true)


func _mutation_slot(cell: int, m: GameData.MutationDef, action: String, key: String, why: String) -> void:
	var from_def: GameData.UnitDef = world.data.units[m.from_unit]
	var to_def: GameData.UnitDef = world.data.units[m.to_unit]
	var lines: Array = ["%s → %s in the %s" % [from_def.name, to_def.name, world.data.buildings[m.building].name],
		UnitInfo.description(to_def), UnitInfo.tooltip_line(to_def), "Change: " + UnitInfo.diff_line(from_def, to_def),
		UnitInfo.stats_line(to_def)]
	if action == "building_mutate":
		lines.append("Sends the nearest %s in." % from_def.name)
	_slot(cell, CommandButton.Icon.UNIT, _short(to_def.name), action, m.id, key,
		{"title": "Mutate into %s" % to_def.name, "cost": m.cost, "supply": to_def.supply - from_def.supply,
		"time": UnitInfo.secs(m.ticks), "lines": lines, "why": why},
		why.is_empty(), _initials(to_def.name), why, m.cost)


func _mutation_why(m: GameData.MutationDef, available: bool, affordable: bool) -> String:
	var extra: int = world.data.units[m.to_unit].supply - world.data.units[m.from_unit].supply
	if not available:
		return "Requires a finished %s" % world.data.buildings[m.building].name
	if not affordable:
		return shortfall_text(m.cost)
	if not world.has_supply_for(local_player, extra):
		return SUPPLY_FULL
	return ""


# --- Ability cells ---




# --- Helpers ---

func _any_hero(units: Array[int]) -> bool:
	for id in active:
		var e := world.get_entity(id)
		if e != null and world.heroes.record_of(e) != null:
			return true
	return false


func _order(action: String, icon: CommandButton.Icon, title: String, lines: Array, enabled: bool,
		why_not := "") -> void:
	var at: Array = Hotkeys.ORDERS[action]
	_slot(at[0], icon, title.split(" ")[0], action, "", at[1], {"title": title, "lines": lines,
		"why": "" if enabled else why_not}, enabled, "", why_not)


func _back() -> void:
	_slot(Hotkeys.BACK[0], CommandButton.Icon.BACK, "Back", "back", "", Hotkeys.BACK[1],
		{"title": "Back", "lines": ["Return to the main card."]}, true)


func _buildable() -> Array[GameData.BuildingDef]:
	var t := _active_unit_type()
	if t.is_empty():
		return [] as Array[GameData.BuildingDef]
	return world.data.buildable_by(t, species)


func _active_unit_type() -> String:
	for id in active:
		var e := world.get_entity(id)
		if e != null and e.is_unit():
			return e.type_id
	return ""


func _slot(slot: int, icon: CommandButton.Icon, label: String, action: String, arg: String, key: String,
		tip: Dictionary, enabled: bool, glyph: String = "", why_not: String = "", cost: Dictionary = {}) -> void:
	var b := _buttons[slot]
	b.configure(icon, label, key, action, arg, glyph)
	b.cost = cost
	var t := tip.duplicate()
	t["key"] = key
	t["lines"] = (t.get("lines", []) as Array).filter(func(l) -> bool: return not str(l).is_empty())
	b.tip = t
	b.tooltip_text = b.plain_tip()
	b.disabled = not enabled
	b.active = not active_action.is_empty() and action == active_action
	b.queue_redraw()
	b.set_meta("why_not", why_not if not why_not.is_empty() else label + " is not available")


func _deny(b: CommandButton) -> void:
	denied.emit(str(b.get_meta("why_not", "Not available")))


func _on_slot_pressed(b: CommandButton) -> void:
	match b.action:
		"mutate_page":
			_page = "mutate"
			refresh()
		"build_page":
			_page = "build"
			refresh()
		"back":
			show_main_page()
		"":
			pass
		_:
			action_pressed.emit(b.action, b.arg)
			if b.action == "mutate" or b.action == "build":
				show_main_page()


func _affordable(cost: Dictionary) -> bool:
	for r: String in cost:
		if world.players[local_player].get(r, 0) < cost[r]:
			return false
	return true


func _role_text(b: GameData.BuildingDef) -> String:
	var parts: Array[String] = []
	if b.is_dropoff():
		parts.append("Resource drop-off")
	if not b.income.is_empty():
		parts.append("Income: %s per minute" % cost_text(b.income))
	if b.supply > 0:
		parts.append("Supply +%d" % b.supply)
	var muts := world.data.mutations_for_building(b.id)
	if not muts.is_empty():
		parts.append("Mutates: " + ", ".join(muts.map(func(m: GameData.MutationDef) -> String:
			return "%s → %s" % [world.data.units[m.from_unit].name, world.data.units[m.to_unit].name])))
	if b.has_tag("upgrade"):
		parts.append("Unlocks upgrades")
	if b.is_tunnel():
		parts.append("Tunnel entrance (%ds trip)" % roundi(UnitInfo.secs(b.tunnel_travel_ticks)))
	var trains := b.produces.filter(func(u: String) -> bool: return world.data.units.has(u))
	if not trains.is_empty():
		parts.append("Trains: " + ", ".join(trains.map(func(u: String) -> String: return world.data.units[u].name)))
	return "  ·  ".join(parts)


## "Not enough minerals" / "Not enough food and minerals" for a cost the
## local player cannot pay, naming exactly what is short.
func shortfall_text(cost: Dictionary) -> String:
	var short: Array[String] = []
	var keys := cost.keys()
	keys.sort()
	for r: String in keys:
		if world.players[local_player].get(r, 0) < cost[r]:
			short.append(r)
	return "Not enough %s" % " and ".join(short) if not short.is_empty() else ""


static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	var keys := cost.keys()
	keys.sort()
	for k: String in keys:
		if cost[k] > 0:
			parts.append("%d %s" % [cost[k], k])
	return ", ".join(parts) if not parts.is_empty() else "free"


static func _initials(name: String) -> String:
	var out := ""
	for w in name.split(" ", false):
		out += w[0]
	return out.substr(0, 2).to_upper()


## Drops the faction word so labels fit ("Soldier Ant" -> "Soldier").
static func _short(name: String) -> String:
	var words := name.split(" ", false)
	if words.size() > 1 and (words[-1] == "Ant" or words[-1] == "Spider"):
		words.remove_at(words.size() - 1)
	var s := " ".join(words)
	return s if s.length() <= 10 else s.substr(0, 9) + "."
