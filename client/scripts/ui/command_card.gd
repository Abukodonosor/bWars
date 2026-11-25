## WC3-style command card: a fixed 4x3 grid. Pages:
##   units    Move M, Stop S, Hold H, Attack A / Gather G, Build B, Mutate U, Burrow V
##   build    the buildings the active builder type can place (from data)
##   mutate   mutations the selection can start (from data)
##   building Train buttons for the active building type (from data)
## It works on the selection's active subgroup (Tab), emits actions, and the
## game turns them into Commands or targeting/placement modes.
extends GridContainer

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Orders = preload("res://scripts/orders.gd")
const CommandButton = preload("command_button.gd")

## action: move | stop | hold | attack | patrol | gather | mutate(arg=mutation id) |
## build(arg=building type) | train(arg=unit type) | burrow | unburrow
signal action_pressed(action: String, arg: String)
## A disabled slot was pressed (hotkey or click); `reason` says why, e.g.
## "Not enough minerals", for the red notification line.
signal denied(reason: String)

const SLOTS := 12
## Order hotkeys are fixed by design: M move, S stop (X alias), H hold,
## A attack, G gather, B build, U mutate, V burrow, P patrol; Q W E R T belong
## to the ability bar. Generated hotkeys (build/mutate/train pages) skip all of
## those, and W/A/S/D (which pan the camera when no units are selected), so
## muscle memory never fires the wrong thing; digits stay control groups.
const RESERVED_KEYS := "MSHAGBUVPQWERTD"
const FALLBACK_KEYS := "ZXCVBNRTFGEQ"
## Extra keys that press the same button as the shown hotkey.
const KEY_ALIASES := {"X": "S"}

var world: World
var local_player := 0
var species := ""
## Whole selection (shared orders) and the active subgroup (type buttons).
var selected: Array[int] = []
var active: Array[int] = []

var _page := "main"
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
	key = KEY_ALIASES.get(key, key)
	for b in _buttons:
		if b.hotkey == key and not b.action.is_empty():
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
	_slot(0, CommandButton.Icon.MOVE, "Move", "move", "", "M", "Move\nOrder units to a point. Shift queues waypoints.", movable)
	_slot(1, CommandButton.Icon.STOP, "Stop", "stop", "", "S", "Stop\nCancel current and queued orders. (X also works)", movable)
	_slot(2, CommandButton.Icon.HOLD, "Hold", "hold", "", "H",
		"Hold position\nStay on the spot; fight only enemies in reach.", movable)
	_slot(3, CommandButton.Icon.ATTACK, "Attack", "attack", "", "A",
		"Attack\nThen left-click an enemy to attack it, or the ground to attack-move.", movable and can_attack,
		"", "This unit cannot attack")
	_slot(4, CommandButton.Icon.GATHER, "Gather", "gather", "", "G",
		"Gather\nHarvest food or minerals and carry them to a drop-off.", movable and can_gather,
		"", "This unit cannot gather")
	var buildable := _buildable()
	_slot(5, CommandButton.Icon.BUILD, "Build", "build_page", "", "B",
		"Build\nPlace a new building." if not buildable.is_empty() else "Build\nThis unit type cannot build.",
		not buildable.is_empty(), "", "This unit cannot build")
	var options := Orders.mutation_options(world, local_player, active, species)
	_slot(6, CommandButton.Icon.MUTATE, "Mutate", "mutate_page", "", "U",
		"Mutate\nPick a mutation, then the worker walks into the building and comes out changed.\n" +
		"Shortcut: right-click a mutation building." if not options.is_empty()
		else "Mutate\nNo mutations for this unit type.", not options.is_empty(), "", "No mutations for this unit")
	if burrowers > 0:
		var down := burrowed < burrowers
		_slot(7, CommandButton.Icon.BURROW, "Burrow" if down else "Unburrow", "burrow" if down else "unburrow", "", "V",
			"Burrow\nGo underground: cannot move, attack or be attacked." if down
			else "Unburrow\nSurface again.", true)
	_slot(8, CommandButton.Icon.PATROL, "Patrol", "patrol", "", "P",
		"Patrol\nWalk back and forth, fighting on the way. Shift adds waypoints.", movable)


func _fill_build_page() -> void:
	var used := ""
	var i := 0
	for b in _buildable():
		if i >= SLOTS - 1:
			break
		var key := _pick_key(b.name, used)
		used += key
		var missing := world.missing_requirements(local_player, b.id)
		var affordable := _affordable(b.cost)
		var tip := "%s\n%s\nCost: %s   Time: %ds" % [b.name, _role_text(b), cost_text(b.cost), _secs(b.build_ticks)]
		var why := ""
		if not missing.is_empty():
			why = "Requires %s" % ", ".join(missing.map(func(m: String) -> String: return world.data.buildings[m].name))
		elif not affordable:
			why = shortfall_text(b.cost)
		if not why.is_empty():
			tip += "\n" + why
		_slot(i, CommandButton.Icon.STRUCTURE, _short(b.name), "build", b.id, key, tip,
			why.is_empty(), _initials(b.name), why, b.cost)
		i += 1
	_slot(SLOTS - 1, CommandButton.Icon.BACK, "Back", "back", "", "Esc", "Back", true)


func _fill_mutate_page() -> void:
	var used := ""
	var i := 0
	for opt in Orders.mutation_options(world, local_player, active, species):
		if i >= SLOTS - 1:
			break
		var m: GameData.MutationDef = opt["mutation"]
		var to_def: GameData.UnitDef = world.data.units[m.to_unit]
		var building_name: String = world.data.buildings[m.building].name
		var extra: int = to_def.supply - world.data.units[m.from_unit].supply
		var supply_ok := world.has_supply_for(local_player, extra)
		var tip := "%s\nMutate in: %s\nCost: %s   Time: %ds   Supply %+d" % [to_def.name, building_name,
			cost_text(m.cost), _secs(m.ticks), extra]
		var why := ""
		if not opt["available"]:
			why = "Requires a finished %s" % building_name
		elif not opt["affordable"]:
			why = shortfall_text(m.cost)
		elif not supply_ok:
			why = SUPPLY_FULL
		if not why.is_empty():
			tip += "\n" + why
		var key := _pick_key(to_def.name, used)
		used += key
		_slot(i, CommandButton.Icon.UNIT, _short(to_def.name), "mutate", m.id, key, tip,
			why.is_empty(), _initials(to_def.name), why, m.cost)
		i += 1
	_slot(SLOTS - 1, CommandButton.Icon.BACK, "Back", "back", "", "Esc", "Back", true)


func _fill_building_page() -> void:
	var used := ""
	var i := 0
	for unit_id in Orders.trainable(world, local_player, active):
		var d: GameData.UnitDef = world.data.units[unit_id]
		var key := _pick_key(d.name, used)
		used += key
		var supply_ok := world.has_supply_for(local_player, d.supply)
		var tip := "Train %s\nCost: %s   Time: %ds   Supply %d" % [d.name, cost_text(d.cost), _secs(d.build_ticks), d.supply]
		var why := shortfall_text(d.cost) if not _affordable(d.cost) else ("" if supply_ok else SUPPLY_FULL)
		if not why.is_empty():
			tip += "\n" + why
		_slot(i, CommandButton.Icon.UNIT, _short(d.name), "train", unit_id, key, tip,
			why.is_empty(), _initials(d.name), why, d.cost)
		i += 1


# --- Helpers ---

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
		tip: String, enabled: bool, glyph: String = "", why_not: String = "", cost: Dictionary = {}) -> void:
	var b := _buttons[slot]
	b.configure(icon, label, key, action, arg, glyph)
	b.cost = cost
	b.tooltip_text = tip + ("\nHotkey: %s" % key if not key.is_empty() else "")
	b.disabled = not enabled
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
		parts.append("Tunnel entrance (%ds trip)" % _secs(b.tunnel_travel_ticks))
	var trains := b.produces.filter(func(u: String) -> bool: return world.data.units.has(u))
	if not trains.is_empty():
		parts.append("Trains: " + ", ".join(trains.map(func(u: String) -> String: return world.data.units[u].name)))
	return "\n".join(parts) if not parts.is_empty() else "Structure"


const SUPPLY_FULL := "Supply is full: build more houses"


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


## First letter of the name that is free and not reserved, else a fallback.
static func _pick_key(name: String, used: String) -> String:
	for ch in name.to_upper():
		if ch >= "A" and ch <= "Z" and not RESERVED_KEYS.contains(ch) and not used.contains(ch):
			return ch
	for ch in FALLBACK_KEYS:
		if not used.contains(ch):
			return ch
	return ""


static func _secs(ticks: int) -> int:
	return roundi(float(ticks) / World.TICK_RATE)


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
