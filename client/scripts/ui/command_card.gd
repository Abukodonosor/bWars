## WC3-style command card: a fixed 4x3 grid. Pages:
##   units    Move, Stop, Attack, Gather / Mutate, Build, Burrow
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

## action: move | stop | attack | hold | patrol | gather | mutate(arg=mutation id) |
## build(arg=building type) | train(arg=unit type) | burrow | unburrow
signal action_pressed(action: String, arg: String)

const SLOTS := 12
## Order hotkeys are fixed by design: A attack, S stop (X alias), B build,
## M move, H hold, G gather, P patrol; Q W E R belong to the ability bar.
## Generated hotkeys (build/train pages) never use W/A/S/D or digits.
const RESERVED_KEYS := "WASD"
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
			if not b.disabled:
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
	_slot(2, CommandButton.Icon.ATTACK, "Attack", "attack", "", "A",
		"Attack-move\nMove, fighting enemies met on the way.", movable and can_attack)
	_slot(3, CommandButton.Icon.GATHER, "Gather", "gather", "", "G",
		"Gather\nHarvest food or minerals and carry them to a drop-off.", movable and can_gather)
	var options := Orders.mutation_options(world, local_player, active)
	_slot(4, CommandButton.Icon.MUTATE, "Mutate", "mutate_page", "", "U",
		"Mutate\nSend workers into a building to become new units." if not options.is_empty()
		else "Mutate\nNo mutations for this unit type.", not options.is_empty())
	var buildable := _buildable()
	_slot(5, CommandButton.Icon.BUILD, "Build", "build_page", "", "B",
		"Build\nPlace a new building." if not buildable.is_empty() else "Build\nThis unit type cannot build.",
		not buildable.is_empty())
	if burrowers > 0:
		var down := burrowed < burrowers
		_slot(6, CommandButton.Icon.BURROW, "Burrow" if down else "Unburrow", "burrow" if down else "unburrow", "", "R",
			"Burrow\nGo underground: cannot move, attack or be attacked." if down
			else "Unburrow\nSurface again.", true)
	_slot(8, CommandButton.Icon.HOLD, "Hold", "hold", "", "H",
		"Hold position\nStand still; fight only enemies already in range.", movable and can_attack)
	_slot(9, CommandButton.Icon.PATROL, "Patrol", "patrol", "", "P",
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
		if not missing.is_empty():
			tip += "\nRequires: %s" % ", ".join(missing.map(func(m: String) -> String: return world.data.buildings[m].name))
		elif not affordable:
			tip += "\nNot enough resources."
		_slot(i, CommandButton.Icon.STRUCTURE, _short(b.name), "build", b.id, key, tip,
			missing.is_empty() and affordable, _initials(b.name))
		i += 1
	_slot(SLOTS - 1, CommandButton.Icon.BACK, "Back", "back", "", "Esc", "Back", true)


func _fill_mutate_page() -> void:
	var used := ""
	var i := 0
	for opt in Orders.mutation_options(world, local_player, active):
		if i >= SLOTS - 1:
			break
		var m: GameData.MutationDef = opt["mutation"]
		var to_def: GameData.UnitDef = world.data.units[m.to_unit]
		var building_name: String = world.data.buildings[m.building].name
		var extra: int = to_def.supply - world.data.units[m.from_unit].supply
		var supply_ok := world.has_supply_for(local_player, extra)
		var tip := "%s\nMutate in: %s\nCost: %s   Time: %ds   Supply %+d" % [to_def.name, building_name,
			cost_text(m.cost), _secs(m.ticks), extra]
		if not opt["available"]:
			tip += "\nRequires a finished %s." % building_name
		elif not opt["affordable"]:
			tip += "\nNot enough resources."
		elif not supply_ok:
			tip += "\nNot enough supply: build more houses."
		var key := _pick_key(to_def.name, used)
		used += key
		_slot(i, CommandButton.Icon.UNIT, _short(to_def.name), "mutate", m.id, key, tip,
			opt["available"] and opt["affordable"] and supply_ok, _initials(to_def.name))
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
		if not _affordable(d.cost):
			tip += "\nNot enough resources."
		elif not supply_ok:
			tip += "\nNot enough supply: build more houses."
		_slot(i, CommandButton.Icon.UNIT, _short(d.name), "train", unit_id, key, tip,
			_affordable(d.cost) and supply_ok, _initials(d.name))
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
		tip: String, enabled: bool, glyph: String = "") -> void:
	var b := _buttons[slot]
	b.configure(icon, label, key, action, arg, glyph)
	b.tooltip_text = tip + ("\nHotkey: %s" % key if not key.is_empty() else "")
	b.disabled = not enabled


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
