## Builds and wires the Evolve side panel (evolve_panel.gd) for a match: the
## panel on the HUD's right edge above the bottom bar, an "Evolve" button
## beside Help, selection updates, node clicks (evolve at the nearest
## building, or arm the building pick when none fits) and the Tech Map
## button. Kept out of game.gd so that file does not grow.
extends RefCounted

const EvolvePanel = preload("evolve_panel.gd")
const EvolutionLogic = preload("evolution_logic.gd")


static func attach(g: Node, species: String) -> EvolvePanel:
	var hud: Node = g.hud
	var p := EvolvePanel.new()
	p.world = g.world
	p.local_player = g.LOCAL_PLAYER
	p.species = species
	hud.get_node("Root").add_child(p)
	var bar: Control = hud.get_node("%BottomBar")
	p.fit_above(-bar.offset_top)
	bar.resized.connect(func() -> void: p.fit_above(-bar.offset_top))
	var help: Node = hud.find_child("HelpButton", true, false)
	if help != null:
		var b := Button.new()
		b.name = "EvolveButton"
		b.text = "Evolve"
		b.tooltip_text = "Evolve panel (E)"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(p.toggle)
		help.add_sibling(b)
	g.selection.changed.connect(func() -> void: p.set_selection(g.selection.active_ids()))
	p.set_selection(g.selection.active_ids())
	p.evolve_requested.connect(func(mid: String, shift: bool) -> void:
		var cmds := EvolutionLogic.commands(g.world, g.LOCAL_PLAYER, g.selection.active_ids(), mid, null, shift)
		if cmds.is_empty():
			g.actions.enter_mutate_pick(mid)
		else:
			g._issue(cmds))
	p.tech_map_requested.connect(func() -> void:
		if g.tech_map != null:
			g.tech_map.toggle())
	return p
