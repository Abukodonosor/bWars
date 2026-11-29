## Main base tier badge beside the supply in the top bar: "T1" or "T2" in a
## small gold frame; the tooltip says what the next tier unlocks (the base's
## Upgrade button on its command card raises it). Reads World.base_tier.
extends Label

const GameData = preload("res://sim/game_data.gd")

var hud: Node
var _tier := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_size_override("font_size", 15)
	add_theme_color_override("font_color", Color("ffd34a"))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.07, 0.02, 0.85)
	bg.border_color = Color("c9a24a")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	bg.content_margin_left = 5
	bg.content_margin_right = 5
	add_theme_stylebox_override("normal", bg)


func _process(_delta: float) -> void:
	if hud == null or hud.world == null:
		return
	var t: int = hud.world.base_tier(hud.local_player)
	if t == _tier:
		return
	_tier = t
	text = "T%d" % t
	tooltip_text = tip(hud.world, hud.local_player) + "\nClick: select the main base (Upgrade on its card, G)."


## "Main base tier N" and, below T2, what upgrading unlocks.
static func tip(world, player: int) -> String:
	var t: int = world.base_tier(player)
	if t >= 2:
		return "Main base tier 2: every building, caste, healer, siege unit, capital and super form is open."
	var up: String = world.base_upgrade_type(player, 2)
	var lines: Array[String] = ["Main base tier 1. Upgrade the base (its Upgrade button) to tier 2%s." % (
		": %s" % world.data.buildings[up].name if not up.is_empty() else "")]
	lines.append("Tier 2 unlocks: " + ", ".join(unlocks(world, player)))
	lines.append("and the tier 2 castes, siege, capitals, super forms and the second hero.")
	return "\n".join(lines)


## Names of the player's race buildings that need base tier 2.
static func unlocks(world, player: int) -> Array[String]:
	var out: Array[String] = []
	for id in unlock_ids(world, player):
		out.append(world.data.buildings[id].name)
	out.sort()
	return out


## Ids of the player's race buildings that need base tier 2.
static func unlock_ids(world, player: int) -> Array[String]:
	var race := ""
	for e in world.entities():
		if e.owner == player and e.kind == 1 and (world.data.buildings[e.type_id] as GameData.BuildingDef).base_tier > 0:
			race = world.data.buildings[e.type_id].faction
			break
	var out: Array[String] = []
	for b: GameData.BuildingDef in world.data.buildings.values():
		if b.faction == race and b.requires_base_tier >= 2 and b.base_tier == 0:
			out.append(b.id)
	return out


## A click selects the main base (its card shows the Upgrade button) and
## centres the camera on it.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or hud == null:
		return
	for e in hud.world.entities():
		if e.owner == hud.local_player and e.kind == 1 and (hud.world.data.buildings[e.type_id] as GameData.BuildingDef).base_tier > 0:
			hud.base_requested.emit(e.id)
			accept_event()
			return
