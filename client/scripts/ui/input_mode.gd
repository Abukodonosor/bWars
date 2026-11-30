## The one place that knows what a left click will do next. Every card
## button, hotkey, spell and menu sets the mode here; Esc or right-click
## (game.gd) cancels back to NORMAL. The mode is always visible: the card
## highlights its button, a label follows the cursor, and the cursor shape
## comes from hover_info.cursor_for via targeting_name().
##
##   NORMAL          select / smart right-click
##   MOVE            M or Move: next click moves
##   ATTACK_MOVE     A or Attack: an enemy = attack it, ground = attack-move
##   PATROL          P or Patrol
##   GATHER_PICK     G or Gather: click a resource node
##   BUILD_PLACE     a building from the build menu: ghost under the cursor
##   MUTATE_PICK     a mutation: click a building that offers it (highlighted)
##   ABILITY_TARGET  a spell that needs a target: range ring and area preview
##   HEAL_TARGET     a healing spell: click a friendly unit
##   RALLY_SET       Rally on a building's card: click where new units go
##   FOLLOW_PICK     F or Follow: click a unit to follow (order_actions.gd)
##   ATTACK_MOVE with arg "force": Force attack (Ctrl+A), own targets too
extends RefCounted

signal changed(mode: int, arg: String)

enum Mode { NORMAL, MOVE, ATTACK_MOVE, PATROL, GATHER_PICK, BUILD_PLACE, MUTATE_PICK, ABILITY_TARGET,
	HEAL_TARGET, RALLY_SET, FOLLOW_PICK }

## Card targeting name per mode (game.gd's click resolution and the cursor
## table use these).
const TARGETING := {
	Mode.MOVE: "move", Mode.ATTACK_MOVE: "attack", Mode.PATROL: "patrol", Mode.GATHER_PICK: "gather",
	Mode.MUTATE_PICK: "mutate", Mode.RALLY_SET: "rally", Mode.HEAL_TARGET: "heal", Mode.ABILITY_TARGET: "ability",
	Mode.FOLLOW_PICK: "follow",
}
## Card button action that the mode highlights.
const BUTTON_ACTION := {
	Mode.MOVE: "move", Mode.ATTACK_MOVE: "attack", Mode.PATROL: "patrol", Mode.GATHER_PICK: "gather",
	Mode.MUTATE_PICK: "mutate_page", Mode.BUILD_PLACE: "build_page", Mode.RALLY_SET: "rally",
	Mode.FOLLOW_PICK: "follow",
}
const LABELS := {
	Mode.MOVE: "Move: click a point",
	Mode.ATTACK_MOVE: "Attack: click an enemy, or the ground to attack-move",
	Mode.PATROL: "Patrol: click the far point",
	Mode.GATHER_PICK: "Gather: click a resource node",
	Mode.BUILD_PLACE: "Place %s",
	Mode.MUTATE_PICK: "%s: click a highlighted building",
	Mode.ABILITY_TARGET: "%s: click a target",
	Mode.HEAL_TARGET: "%s: click a friendly unit",
	Mode.RALLY_SET: "Rally: click where new units should go",
	Mode.FOLLOW_PICK: "Follow: click a unit",
}

var mode: int = Mode.NORMAL
## Building id (BUILD_PLACE), mutation id (MUTATE_PICK), ability id
## (ABILITY_TARGET / HEAL_TARGET); "" otherwise.
var arg := ""
## Display name for the label's %s (building, unit or ability name).
var arg_name := ""


func is_normal() -> bool:
	return mode == Mode.NORMAL


## Switches to `m` (whatever was armed before is dropped).
func enter(m: int, a := "", display := "") -> void:
	mode = m
	arg = a
	arg_name = display
	changed.emit(mode, arg)


## The one way into building placement (card click and hotkey alike).
func enter_build_place(building_id: String, display: String) -> void:
	enter(Mode.BUILD_PLACE, building_id, display)


func cancel() -> void:
	if mode == Mode.NORMAL:
		return
	enter(Mode.NORMAL)


func targeting_name() -> String:
	return TARGETING.get(mode, "")


func placing() -> String:
	return arg if mode == Mode.BUILD_PLACE else ""


func button_action() -> String:
	return BUTTON_ACTION.get(mode, "")


## Text for the label by the cursor ("" in NORMAL).
func label() -> String:
	if mode == Mode.NORMAL:
		return ""
	var text: String = LABELS[mode]
	if text.contains("%s"):
		text = text % arg_name
	return text + "   (Shift: more, Esc / right-click: cancel)"
