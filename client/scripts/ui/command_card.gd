## WC3-style command card: a fixed 4x3 grid where an order always sits in
## the same slot with the same key (hotkeys.gd holds the table). Pages:
##   main      unit orders (heroes: no gather / build / mutate)
##   build     buildings the active builder can place
##   mutate    Evolve: every step the selection can take (type mutations,
##             infusions, ascension), locked ones with the reason; Tree (T)
##   building  trains (W E R ...) and the mutations a building offers
## Spells are not here: they sit in the centre panel beside the stats
## (ability_bar.gd), and their hotkeys work from there.
## It works on the selection's active subgroup (Tab), emits actions, and the
## game turns them into Commands or targeting/placement modes.
extends GridContainer

const CardPages = preload("card_pages.gd")
const ResearchPage = preload("research_page.gd")
const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Orders = preload("res://scripts/orders.gd")
const CommandButton = preload("command_button.gd")
const Hotkeys = preload("hotkeys.gd")
const UnitInfo = preload("unit_info.gd")
const EvolutionLogic = preload("evolution_logic.gd")
const FusionLogic = preload("fusion_logic.gd")
const BuildMenu = preload("build_menu.gd")
const Badge = preload("unit_class_badge.gd")
const CardTags = preload("card_tags.gd")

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
## Build page role tab (build_menu.gd): 0 Basic, 1 Advanced.
var _build_tab := 0
## Action of the button whose mode is armed (input_mode.gd): drawn lit.
var active_action := ""
## Buildings the last base upgrade unlocked: their build buttons say NEW
## until one is placed (game_events.gd fills it).
var new_unlocks: Array[String] = []
var _buttons: Array[CommandButton] = []


## The page builders (card_pages.gd).
var pages := CardPages.new(self)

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
	if world != null:
		_fill_pages()
	for b in _buttons:
		if b.action.is_empty() and b.icon_kind == CommandButton.Icon.NONE:
			b.disabled = true


func _fill_pages() -> void:
	var units := Orders.own_units(world, local_player, selected, true)
	if units.is_empty():
		if _page == "research" and ResearchPage.building(self) != null:
			ResearchPage.fill(self)
			return
		if _page == "heroes" and CardPages.HeroPage.base(self) != null:
			CardPages.HeroPage.fill(self)
			return
		_page = "main"
		_fill_building_page()
	else:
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
	b.set_meta("role", "")
	b.set_meta("gold", false)
	b.set_meta("new", new_unlocks.has(arg) and action == "build")
	b.configure(icon, label, key, action, arg, glyph)
	b.set_cost(cost, world.players[local_player])
	var t := tip.duplicate()
	t["key"] = key
	t["lines"] = (t.get("lines", []) as Array).filter(func(l) -> bool: return not str(l).is_empty())
	var cls := Badge.for_action(world.data, action, arg)
	b.set_meta("badge", cls)
	b.set_meta("tag", CardTags.for_action(world.data, action, arg, _active_unit_type()))
	if not cls.is_empty():
		t["lines"].append("%s unit.  (%s)" % [cls.capitalize(), Badge.LEGEND])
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
			# The Evolve page also slides in the evolve side panel (game listens).
			action_pressed.emit("evolve_panel", "")
		"build_page":
			_page = "build"
			_build_tab = 0
			refresh()
		"research_page":
			_page = "research"
			refresh()
		"hero_page":
			_page = "heroes"
			refresh()
		"build_tab":
			_build_tab = int(b.arg)
			refresh()
		"back":
			show_main_page()
		"":
			pass
		_:
			action_pressed.emit(b.action, b.arg)
			if b.action == "mutate" or b.action == "build" or b.action == "evolution_tree":
				show_main_page()


func _affordable(cost: Dictionary) -> bool:
	for r: String in cost:
		if world.players[local_player].get(r, 0) < cost[r]:
			return false
	return true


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


# --- Moved to scripts/ui/card_pages.gd (entry points other code calls) ---

func _fill_build_page() -> void: pages._fill_build_page()

func _fill_building_page() -> void: pages._fill_building_page()

func _fill_mutate_page() -> void: pages._fill_mutate_page()

func _fill_unit_page(units: Array[int]) -> void: pages._fill_unit_page(units)

func _mutation_slot(cell: int, m: GameData.MutationDef, action: String, key: String, why: String) -> void: pages._mutation_slot(cell, m, action, key, why)

func _role_text(b: GameData.BuildingDef) -> String: return pages._role_text(b)
