## F12 help: Controls (built from hotkeys.gd, so it never drifts from the
## real keys) and a Glossary (concepts, then every unit, building, hero and
## mutation of each faction, with the descriptions and tooltips from data).
## Opening it pauses the match; F12, Esc or Close resumes.
extends Control

const World = preload("res://sim/world.gd")
const GameData = preload("res://sim/game_data.gd")
const Hotkeys = preload("hotkeys.gd")
const UnitInfo = preload("unit_info.gd")
const CommandCard = preload("command_card.gd")

const CONCEPTS := [
	["Resources", "Workers gather [b]minerals[/b] (crystals) and [b]food[/b] (fruit and fungus) and carry them to the Hive, Nest or a Feeder. Each node runs out: select it to see how much is left and when it will be gone."],
	["Supply", "Every unit uses supply. Hives and houses (Fungus Garden, Cocoon Larder) raise the cap; when it is full nothing more can be trained or mutated."],
	["Mutation", "There are no barracks: every warrior was a worker once. Select a worker and right-click a mutation building (or press T and pick one); it walks in, disappears for the mutation time (a bar shows progress) and comes out as the new unit. Each worker you mutate is a worker you stop mining with."],
	["Evolution", "Warriors evolve too: right-click another mutation building with fighters selected (or Evolve, T). Every building leaves a trait for good and an element, so the path matters; a fighter must earn each step in combat (hits, kills, battles: the Evolve panel, E, shows the bars; a gold arrow on the portrait means ready). 3 and 4 different buildings make it Elite and Apex; a fighter that went through all of them and holds all four elements ascends into the super form. T opens the Evolution Tree."],
	["Elements", "Four elements on a ring, each strong against the next: Water beats Fire (+30%, and its hits put burns out), Fire beats Metal (melts plating), Metal beats Earth, Earth beats Water. Opposites (Fire and Earth, Water and Metal) are neutral. Two elements make a hybrid (Steam, Lava, Mud, Molten, Rust, Iron Colossus) that softens its counters. Enemy elements show as a coloured diamond by their health bar: scout, then evolve the counter."],
	["Cooperative building", "Bigger buildings need two or more workers on site. Placing one sends the workers it needs from your selection; more helpers (right-click the site) build faster."],
	["Heroes", "One hero per army, summoned at the altar. Heroes gain experience from kills, level up, learn abilities with skill points (L, or Ctrl + the ability key), unlock new abilities and change form at levels 5 and 10. A fallen hero can be revived at the altar."],
	["Day and night", "Time passes in the top-centre clock. At night sight is shorter and some creatures hunt."],
	["Combat", "Damage types (bite, chitin, acid, poison, pierce) do more or less against armor types (light, medium, armored, structure). Pierce shreds light units, chitin cracks armored ones and buildings, acid melts structures, poison eats light units."],
]

var world: World
## Extra [title, bbcode] pages after Controls and Glossary (the match options
## page comes from client/scripts/match_rules_view.gd).
var extra_pages: Array = []
var _tabs: TabContainer
var _was_paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HudFrame"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(900, 620)
	panel.position = -panel.custom_minimum_size / 2.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "Bug Wars help  (F12)"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.focus_mode = Control.FOCUS_NONE
	close.name = "Close"
	close.text = "  Close  "
	close.pressed.connect(close_panel)
	head.add_child(close)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)


func is_open() -> bool:
	return visible


func toggle() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	_rebuild()
	visible = true
	_was_paused = get_tree().paused
	get_tree().paused = true


func close_panel() -> void:
	visible = false
	get_tree().paused = _was_paused


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.keycode == KEY_F12):
		close_panel()
		get_viewport().set_input_as_handled()


## The text of a tab (tests and the start menu read it).
func tab_text(name_: String) -> String:
	var page := _tabs.get_node_or_null(name_)
	return page.get_child(0).get_parsed_text() if page != null else ""


func _rebuild() -> void:
	for c in _tabs.get_children():
		c.queue_free()
		_tabs.remove_child(c)
	_page("Controls", controls_bbcode())
	_page("Glossary", glossary_bbcode(world))
	for p: Array in extra_pages:
		_page(p[0], p[1])


func _page(name_: String, bbcode: String) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = name_
	_tabs.add_child(scroll)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.text = bbcode
	scroll.add_child(text)


static func controls_bbcode() -> String:
	var lines: Array[String] = [preload("beginner/controls_card.gd").bbcode(), "[b]Mouse[/b]",
		"Left-click: select (Shift adds, Ctrl or double-click: all of that type on screen). Drag: box select.",
		"Right-click: move, attack an enemy, gather a resource, enter a mutation building, build on a site; with a building selected, set its rally point. Shift queues orders.",
		"Camera: screen edge, arrow keys, middle-drag, minimap click; wheel zooms. Letter keys are always hotkeys, never camera movement.",
		"", "[b]Command card[/b] (orders always in the same slot)"]
	var names := {"move": "Move", "stop": "Stop", "hold": "Hold position", "attack": "Attack / attack-move",
		"patrol": "Patrol", "gather": "Gather", "build_page": "Build menu", "mutate_page": "Mutate menu",
		"burrow": "Burrow / unburrow"}
	for action: String in names:
		lines.append("[color=#ffd34a]%s[/color]  %s" % [Hotkeys.ORDERS[action][1], names[action]])
	lines.append("[color=#ffd34a]X[/color]  Stop (alias)")
	lines.append("[color=#ffd34a]Q W E R[/color]  spells of the selected hero or caster (centre panel, beside the stats)   [color=#ffd34a]T D F[/color]  more spells")
	lines.append("[color=#ffd34a]Ctrl[/color] + spell key, or the [color=#ffd34a]+[/color] badge on a spell: learn it (heroes with skill points)")
	lines.append("[color=#ffd34a]%s[/color]  on a building: train / mutate options in order" % " ".join(Hotkeys.PRODUCTION_KEYS.slice(0, 4)))
	lines.append("[color=#ffd34a]Y[/color]  rally on a building (right-click works too); [color=#ffd34a]Shift[/color]+click adds waypoints; [color=#ffd34a]A[/color] attack-move rally; [color=#ffd34a]C[/color] or [color=#ffd34a]Ctrl+Y[/color] clear")
	lines.append("[color=#ffd34a]Ctrl[/color]+click a numbered waypoint marker (units or rally routes) to remove it")
	lines.append("[color=#ffd34a]Esc[/color]  back / cancel targeting")
	lines.append("")
	lines.append("[b]Selection and camera[/b]")
	lines.append("[color=#ffd34a]Ctrl+1-9[/color] set group   [color=#ffd34a]1-9[/color] recall (twice: centre)   [color=#ffd34a]Tab[/color] next type in a mixed selection")
	lines.append("Unit icons: [color=#e0402f]◆[/color] melee   [color=#4fd64a]◆[/color] ranged   [color=#3f8cff]◆[/color] magic (diamond in the top-right corner)   Grid: click keeps a type, Shift+click drops it, Ctrl+click takes all on screen")
	lines.append("Resources: [b][color=#7ddc4a]Green = food[/color], [color=#4fb3ff]blue crystal = minerals[/color], [color=#ffcf5a]gold = supply[/color][/b] (costs show -N supply used, +N supply given)")
	var roles: Array[String] = []
	var RB = preload("hero_role_badge.gd")
	for r: String in RB.ROLES:
		roles.append("[color=#%s]■[/color] %s" % [(RB.ROLES[r][1] as Color).to_html(false), RB.ROLES[r][0]])
	lines.append("Hero roles (badge on hero buttons, avatars and the portrait): " + "   ".join(roles) + "   (" + RB.legend().trim_prefix("Hero roles: ") + ")")
	lines.append("[color=#ffd34a]F1 F2 F3[/color] select hero 1-3 (twice: centre)   [color=#ffd34a]F8[/color] next idle worker (Shift or twice: all)   [color=#ffd34a]F7[/color] fog of war on/off (eye on the minimap)   [color=#ffd34a]F12[/color] this help   [color=#ffd34a]F10[/color] FPS overlay   [color=#ffd34a]F9[/color] collision overlay (debug)   [color=#ffd34a]Ctrl+F9[/color] path overlay (paths, slots, blocked cells of the selection)   [color=#ffd34a]Shift+Esc[/color] main menu")
	return "\n".join(lines)


static func glossary_bbcode(world_: World) -> String:
	var out: Array[String] = []
	for c: Array in CONCEPTS:
		out.append("[b][color=#ffd34a]%s[/color][/b]\n%s\n" % [c[0], c[1]])
	if world_ == null:
		return "\n".join(out)
	var data: GameData = world_.data
	var factions: Array = data.factions.keys()
	factions.sort()
	for f: String in factions:
		out.append("[font_size=20][b]%s[/b][/font_size]" % data.factions[f].name)
		out.append("[b]Units[/b]")
		var units: Array = data.units.values().filter(func(u: GameData.UnitDef) -> bool: return u.faction == f)
		units.sort_custom(func(a: GameData.UnitDef, b: GameData.UnitDef) -> bool: return a.name < b.name)
		for u: GameData.UnitDef in units:
			out.append("[color=#ffd34a]%s[/color] — %s %s\n    [color=#b89a6a]%s[/color]" % [u.name, UnitInfo.description(u),
				UnitInfo.tooltip_line(u), UnitInfo.stats_line(u)])
		out.append("\n[b]Buildings[/b]")
		var buildings: Array = data.buildings.values().filter(func(b: GameData.BuildingDef) -> bool: return b.faction == f)
		buildings.sort_custom(func(a: GameData.BuildingDef, b: GameData.BuildingDef) -> bool: return a.name < b.name)
		for b: GameData.BuildingDef in buildings:
			var req := ""
			if not b.requires.is_empty():
				req = "  Requires " + ", ".join(b.requires.map(func(r: String) -> String:
					return data.buildings[r].name if data.buildings.has(r) else r))
			out.append("[color=#ffd34a]%s[/color] — %s %s\n    [color=#b89a6a]Cost %s%s[/color]" % [b.name, UnitInfo.description(b),
				UnitInfo.tooltip_line(b), CommandCard.cost_text(b.cost), req])
		out.append("\n[b]Mutations[/b]")
		for m: GameData.MutationDef in data.mutations.values():
			if not data.units.has(m.from_unit) or data.units[m.from_unit].faction != f:
				continue
			out.append("%s → [color=#ffd34a]%s[/color] in the %s  ([color=#b89a6a]%s, %ds; %s[/color])" % [
				data.units[m.from_unit].name, data.units[m.to_unit].name, data.buildings[m.building].name,
				CommandCard.cost_text(m.cost), roundi(UnitInfo.secs(m.ticks)),
				UnitInfo.diff_line(data.units[m.from_unit], data.units[m.to_unit])])
		out.append("")
	return "\n".join(out)
