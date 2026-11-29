## Match UI setup for game.gd: evolution screens and step names, fog of war
## and its eye button, and the sandbox or demo-tour layer.
extends RefCounted

const Game = preload("res://scripts/game.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Selection = preload("res://scripts/selection.gd")
const MapData = preload("res://sim/map_data.gd")
const FogView = preload("res://scripts/fog/fog_view.gd")
const Vision = preload("res://sim/vision.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")
const FogButton = preload("res://scripts/fog/fog_button.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")
const EvolutionTreeView = preload("res://scripts/ui/evolution_tree_view.gd")
const TechMapHook = preload("res://scripts/techmap/techmap_hook.gd")
const EvolvePanelHook = preload("res://scripts/ui/evolve_panel_hook.gd")
const SandboxPanel = preload("res://scripts/ui/sandbox_panel.gd")
const DemoTourPlayer = preload("res://scripts/demo_tour_player.gd")

## The match (game.gd).
var g: Node3D

var sandbox_panel: SandboxPanel:
	get: return g.sandbox_panel
	set(value): g.sandbox_panel = value
var tour_player: DemoTourPlayer:
	get: return g.tour_player
	set(value): g.tour_player = value
var world: World:
	get: return g.world
var selection: Selection:
	get: return g.selection
var opts: Dictionary:
	get: return g.opts
var map: MapData:
	get: return g.map
var species: Array[String]:
	get: return g.species
var evolution_view: EvolutionTreeView:
	get: return g.evolution_view
	set(value): g.evolution_view = value
var evolve_panel: Control:
	get: return g.evolve_panel
	set(value): g.evolve_panel = value
var tech_map: Control:
	get: return g.tech_map
	set(value): g.tech_map = value
var _pointer: Vector2:
	get: return g._pointer
	set(value): g._pointer = value
var _restore_message: String:
	get: return g.game_start._restore_message
	set(value): g.game_start._restore_message = value
var views: Node3D:
	get: return g.views
var hud: CanvasLayer:
	get: return g.hud
var fog: FogView:
	get: return g.fog
	set(value): g.fog = value
var fog_button: FogButton:
	get: return g.fog_button
	set(value): g.fog_button = value


func _init(game: Node3D) -> void:
	g = game


## Evolution Tree screen and the HUD button for it; every player's species
## goes to the sim (evolution reads it for set bonuses and the super form).
func _setup_evolution() -> void:
	for p in mini(species.size(), world.species.size()):
		world.set_species(p, species[p])
	evolution_view = EvolutionTreeView.new()
	evolution_view.name = "EvolutionTree"
	evolution_view.world = world
	evolution_view.local_player = Game.LOCAL_PLAYER
	evolution_view.species = species[Game.LOCAL_PLAYER]
	hud.help_panel.add_sibling(evolution_view)
	var help_button: Node = hud.find_child("HelpButton", true, false)
	if help_button != null:
		var b := Button.new()
		b.name = "EvolutionTreeButton"
		b.text = "Tree"
		b.tooltip_text = "Evolution Tree (T)"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_toggle_evolution_tree)
		help_button.add_sibling(b)
	tech_map = TechMapHook.attach(hud, world, Game.LOCAL_PLAYER, species[Game.LOCAL_PLAYER])
	evolve_panel = EvolvePanelHook.attach(g, species[Game.LOCAL_PLAYER])


## Applies the match fog settings to the sim (match setup, before tick 0)
## and builds the client side. Mode: --fog, else the saved start-screen
## choice. Reveal is allowed vs bot and in the sandbox (every match the
## client starts today), not with --no-reveal (official versus).
func _setup_fog() -> void:
	var fs := FogSettings.load_fog()
	# Stage 1: the match rules decide fog (Classic = off); a stale saved [fog] mode must not
	# turn it back on. --fog still overrides for testing.
	var mode: String = str(opts["fog"]) if FogSettings.MODES.has(str(opts["fog"])) else str(world.rules.fog)
	var allow := not bool(opts["no-reveal"])
	if map == null:
		# The demo base spans -MAP_HALF..MAP_HALF: one vision cell per 2 units.
		var cells := int(Game.MAP_HALF)
		world.vision.set_grid(cells, cells, 2 * Fixed.SCALE, PackedInt32Array(),
			Vector2i(Fixed.from_float(-Game.MAP_HALF), Fixed.from_float(-Game.MAP_HALF)))
	# A saved eye-toggle reveal comes back only in the sandbox; a normal match always starts under fog.
	world.configure_fog({"mode": mode, "allow_reveal": allow, "reveal_map": allow and fs.reveal and bool(opts["arena"])})
	fog = FogView.new()
	fog.name = "FogOfWar"
	fog.issue = func(c: Command) -> void: world.issue(c)
	g.add_child(fog)
	fog.setup(world, Game.LOCAL_PLAYER, allow, fs)
	views.shows = fog.shows


## The eye button sits in the minimap frame's button column when the HUD has
## one (%MinimapButtons), else over the minimap's top-right corner.
func _setup_fog_button() -> void:
	hud.minimap.fog = fog
	fog_button = FogButton.new()
	fog_button.toggled_fog.connect(g.toggle_fog)
	var column := hud.get_node_or_null("%MinimapButtons")
	if column != null:
		column.add_child(fog_button)
	else:
		hud.minimap.add_child(fog_button)
		fog_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	fog_button.refresh(fog.button_state())


func _setup_sandbox_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SandboxLayer"
	layer.layer = 4
	g.add_child(layer)
	if bool(opts["tour"]):
		tour_player = DemoTourPlayer.new()
		tour_player.name = "DemoTour"
		g.add_child(tour_player)
		tour_player.setup(g, DemoTourPlayer.read_script())
		hud.show_message("Demo tour: sit back (Esc skips)", 4.0)
		return
	sandbox_panel = SandboxPanel.new()
	sandbox_panel.game = g
	layer.add_child(sandbox_panel)
	sandbox_panel.load_entries(world.data)
	sandbox_panel.sync_from_game()
	var open := Button.new()
	open.name = "SandboxButton"
	open.text = "Sandbox"
	open.tooltip_text = "Sandbox tools (Ctrl+Shift+D)"
	open.focus_mode = Control.FOCUS_NONE
	open.position = Vector2(12, 12)
	open.pressed.connect(sandbox_panel.toggle)
	layer.add_child(open)
	hud.show_message(_restore_message if not _restore_message.is_empty() else
		"Demo / Sandbox: Ctrl+Shift+D (or the Sandbox button) opens the tools", 6.0)


## Card and targeting label for an evolution step.
func _step_name(m: GameData.MutationDef) -> String:
	for id in selection.active_ids():
		var u := world.get_entity(id)
		if u != null and u.is_unit() and world.mutation_rules.resolve(u, _any_building(m.building), m.id) != null:
			return EvolutionLogic.step_title(world, u, m)
	return "Evolve"


func _any_building(type_id: String) -> Entity:
	for e in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == Game.LOCAL_PLAYER and e.type_id == type_id and not e.constructing:
			return e
	return null


## Fog check for effects at a ground point (spell areas, eggs, splashes).
func _vfx_point_shown(p: Vector2i) -> bool:
	if fog == null or not world.fog_enabled or fog.revealed():
		return true
	return world.vision.visibility(Game.LOCAL_PLAYER, fog.cell_of(p)) == Vision.VISIBLE


func _toggle_evolution_tree() -> void:
	evolution_view.selection = selection.active_ids()
	evolution_view.toggle()


## The real cursor (windowed); headless keeps the last pushed motion.
func _sync_pointer() -> void:
	if DisplayServer.get_name() != "headless":
		_pointer = g.get_viewport().get_mouse_position()
