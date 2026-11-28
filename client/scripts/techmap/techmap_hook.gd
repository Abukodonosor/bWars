## Puts the Race Tech Map into a match: the view (live states for the local
## player, the species switch limited to the player's own race) beside the
## help panel, and a "Tech" button on the HUD top strip. game.gd keeps the
## keys (Shift+T toggles, Esc closes; plain T is the Evolution Tree).
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const TechMapView = preload("techmap_view.gd")
const Sources = preload("techmap_sources.gd")


static func attach(hud: Node, world, player: int, species: String) -> TechMapView:
	var v := TechMapView.new()
	v.name = "TechMap"
	v.data = world.data
	v.world = world
	v.local_player = player
	var faction := _faction_of(world.data, species, world, player)
	v.sides = Sources.sides_for(world.data, faction)
	for i in v.sides.size():
		if v.sides[i]["species"] == species:
			v.side = i
	var help: Node = hud.find_child("HelpButton", true, false)
	if help == null:
		hud.add_child(v)
		return v
	hud.help_panel.add_sibling(v)
	var b := Button.new()
	b.name = "TechMapButton"
	b.text = "Tech"
	b.tooltip_text = "Race Tech Map (Shift+T): how and what you can get"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(v.toggle)
	help.add_sibling(b)
	return v


static func _faction_of(data: GameData, species: String, world, player: int) -> String:
	if data.species.has(species):
		return data.species[species]
	for e in world.entities():
		if e.owner == player and data.units.has(e.type_id):
			return (data.units[e.type_id] as GameData.UnitDef).faction
	return ""
