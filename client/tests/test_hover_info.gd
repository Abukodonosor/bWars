## Hover classification, highlight colours, the cursor-state table, Shift
## detail lines and range rings (hover_info.gd). Headless, no scene tree.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const HoverInfo = preload("res://scripts/hover_info.gd")
const K = HoverInfo.Kind
const C = HoverInfo.Cursor


func test_classify_friend_enemy_neutral_resource() -> void:
	var w := H.make_world(1)
	var mine := w.get_entity(H.first_id(w, 0, "ant_worker"))
	var theirs := w.get_entity(H.ids_of(w, 1, "ant_worker")[0]) if not H.ids_of(w, 1, "ant_worker").is_empty() \
		else w.spawn_unit("ant_worker", 1, H.at(20, 20))
	var creep := w.spawn_unit("ant_soldier", -1, H.at(10, 10))
	var node := w.spawn_resource("minerals", 500, H.at(5, 5))
	check_eq(HoverInfo.classify(mine, 0), K.FRIENDLY, "own unit")
	check_eq(HoverInfo.classify(theirs, 0), K.ENEMY, "other player's unit")
	check_eq(HoverInfo.classify(creep, 0), K.NEUTRAL, "creep (owner -1)")
	check_eq(HoverInfo.classify(node, 0), K.RESOURCE, "resource node")
	check_eq(HoverInfo.classify(null, 0), K.NONE, "nothing")
	check_eq(HoverInfo.classify(theirs, 1), K.FRIENDLY, "relative to the viewing player")


func test_colours_by_kind_and_creep_difficulty() -> void:
	var w := H.make_world(1)
	var node := w.spawn_resource("food", 500, H.at(5, 5))
	check_eq(HoverInfo.color_for(K.FRIENDLY, null), HoverInfo.FRIEND_COLOR, "friendly green")
	check_eq(HoverInfo.color_for(K.ENEMY, null), HoverInfo.ENEMY_COLOR, "enemy red")
	check_eq(HoverInfo.color_for(K.RESOURCE, node), HoverInfo.RESOURCE_COLORS["food"], "food yellow")
	check_eq(HoverInfo.difficulty(1)[1], "Easy", "level 1 creeps are easy (green)")
	check_eq(HoverInfo.difficulty(3)[1], "Moderate", "level 3 yellow")
	check_eq(HoverInfo.difficulty(5)[1], "Hard", "level 5 orange")
	check_eq(HoverInfo.difficulty(9)[1], "Deadly", "level 9 red")
	check_eq(HoverInfo.color_for(K.NEUTRAL, null, 5), HoverInfo.difficulty(5)[0], "creep ring takes the difficulty colour")


func test_cursor_table() -> void:
	# kind, units, workers, can_attack, own_site, targeting, ability, placing -> cursor
	var rows := [
		[K.NONE, false, false, false, false, "", false, false, C.ARROW, "nothing selected, ground"],
		[K.FRIENDLY, false, false, false, false, "", false, false, C.FRIEND, "nothing selected, over own"],
		[K.ENEMY, false, false, false, false, "", false, false, C.ARROW, "nothing selected, over enemy"],
		[K.NONE, true, false, false, false, "", false, false, C.MOVE, "units, over ground: move"],
		[K.ENEMY, true, false, true, false, "", false, false, C.ATTACK, "units, over enemy: attack sword"],
		[K.NEUTRAL, true, false, true, false, "", false, false, C.ATTACK, "units, over a creep: attack"],
		[K.ENEMY, true, true, false, false, "", false, false, C.ARROW, "units that cannot hit it: plain arrow"],
		[K.RESOURCE, true, true, false, false, "", false, false, C.GATHER, "workers, over a node: gather"],
		[K.RESOURCE, true, false, false, false, "", false, false, C.MOVE, "soldiers over a node: move"],
		[K.FRIENDLY, true, true, false, true, "", false, false, C.BUILD, "workers, over own site: build/help"],
		[K.FRIENDLY, true, false, false, false, "", false, false, C.FRIEND, "units, over own unit"],
		[K.ENEMY, true, false, true, false, "attack", false, false, C.ATTACK_CROSSHAIR, "after A: red crosshair"],
		[K.FRIENDLY, true, false, false, false, "attack", false, false, C.FORCE_ATTACK, "after A over own: force attack (broken chain)"],
		[K.FRIENDLY, true, false, false, false, "follow", false, false, C.FOLLOW, "after F: chain cursor"],
		[K.NONE, true, false, false, false, "attack", false, false, C.CROSSHAIR, "after A over ground: neutral crosshair"],
		[K.NONE, true, false, false, false, "move", false, false, C.CROSSHAIR, "after M: crosshair"],
		[K.ENEMY, true, false, true, false, "", true, false, C.ABILITY, "ability armed: ability cursor"],
		[K.NONE, true, true, false, false, "", false, true, C.ARROW, "placing a building: arrow (ghost shows)"],
	]
	for r: Array in rows:
		check_eq(HoverInfo.cursor_for(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]), r[8], r[9])


func test_shift_details_friend_and_enemy() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var mine := w.get_entity(H.first_id(w, 0, "ant_worker"))
	mine.carry_amount = 5
	mine.carry_resource = "minerals"
	var lines := HoverInfo.detail_lines(w, mine, 0)
	check(lines[0].begins_with("Worker Ant") or lines[0].length() > 0, "title")
	check(lines[1].begins_with("HP "), "HP numbers")
	check(Array(lines).has("Doing: idle"), "own unit: current order (%s)" % [lines])
	check(Array(lines).has("Carrying 5 minerals"), "own unit: cargo")
	var foe := w.spawn_unit("ant_soldier", 1, H.at(12, 12))
	var foe_lines := HoverInfo.detail_lines(w, foe, 0)
	check(Array(foe_lines).any(func(l: String) -> bool: return l.contains("Damage") and l.contains("Range")),
		"enemy: damage, attack type, range (%s)" % [foe_lines])
	check(not Array(foe_lines).any(func(l: String) -> bool: return l.begins_with("Doing:")), "enemy: no private orders")
	var creep := w.spawn_unit("ant_soldier", -1, H.at(14, 14))
	check(HoverInfo.detail_lines(w, creep, 0, 3)[0].contains("Level 3 creep (Moderate)"), "creep level and difficulty")


func test_ranges_for_units_and_towers() -> void:
	var w := H.make_world(1)
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(12, 12))
	var r := HoverInfo.ranges(w, soldier)
	check(r.x > 0.0 and r.y >= r.x, "a soldier has an attack reach and a larger sight (%s)" % r)
	var hive := w.get_entity(H.first_id(w, 0, "ant_hive"))
	check_eq(HoverInfo.ranges(w, hive), Vector2.ZERO, "a plain building has no range ring")
