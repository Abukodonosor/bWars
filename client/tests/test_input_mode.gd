## The input-mode state machine (ui/input_mode.gd): every mode from NORMAL,
## switching between modes, cancel, and what each mode tells the rest of
## the HUD (targeting name, placing, lit button, cursor label).
extends "res://sim/tests/test_case.gd"

const InputMode = preload("res://scripts/ui/input_mode.gd")
const M = InputMode.Mode


func test_every_mode_enters_and_cancels_back_to_normal() -> void:
	var expect := {
		M.MOVE: ["move", "move"], M.ATTACK_MOVE: ["attack", "attack"], M.PATROL: ["patrol", "patrol"],
		M.GATHER_PICK: ["gather", "gather"], M.MUTATE_PICK: ["mutate", "mutate_page"],
		M.BUILD_PLACE: ["", "build_page"], M.ABILITY_TARGET: ["ability", ""], M.HEAL_TARGET: ["heal", ""],
		M.RALLY_SET: ["rally", "rally"],
	}
	for m: int in expect:
		var im = InputMode.new()
		check(im.is_normal() and im.label().is_empty(), "starts NORMAL with no label")
		im.enter(m, "x", "Thing")
		check_eq(im.mode, m, "entered %s" % M.keys()[m])
		check_eq(im.targeting_name(), expect[m][0], "%s targeting name" % M.keys()[m])
		check_eq(im.button_action(), expect[m][1], "%s lights its button" % M.keys()[m])
		check(not im.label().is_empty() and im.label().contains("cancel"), "%s label says how to cancel" % M.keys()[m])
		im.cancel()
		check(im.is_normal() and im.arg.is_empty() and im.label().is_empty(), "%s: cancel returns to NORMAL" % M.keys()[m])


func test_switching_modes_drops_the_old_one() -> void:
	var im = InputMode.new()
	im.enter(M.BUILD_PLACE, "ant_house", "Fungus Garden")
	check_eq(im.placing(), "ant_house", "placing the house")
	check(im.label().contains("Fungus Garden"), "label names the building")
	im.enter(M.ATTACK_MOVE)
	check_eq(im.placing(), "", "attack drops the placement")
	check_eq(im.targeting_name(), "attack", "now attacking")


func test_changes_are_signalled_once() -> void:
	var im = InputMode.new()
	var seen: Array = []
	im.changed.connect(func(m: int, a: String) -> void: seen.append([m, a]))
	im.enter(M.MUTATE_PICK, "mut_ant_worker_to_soldier", "Soldier Ant")
	im.cancel()
	im.cancel()
	check_eq(seen, [[M.MUTATE_PICK, "mut_ant_worker_to_soldier"], [M.NORMAL, ""]], "enter + one cancel; a second cancel is a no-op")
