extends "res://sim/tests/test_case.gd"

const MapDocument = preload("res://editor/map/map_document.gd")


func _doc() -> MapDocument:
	var doc := MapDocument.new()
	doc.new_map(16, 16, "t")
	return doc


func test_brush_stroke_is_one_undo_step() -> void:
	var doc := _doc()
	var before := doc.to_json()
	doc.begin_edit("Raise")
	for i in 10:
		doc.apply_brush(MapDocument.Brush.RAISE, Vector2(8 + i, 8), 3.0, 0.5)
	doc.commit_edit()
	var after := doc.to_json()
	check(after != before, "terrain changed")
	check_eq(doc.history.labels().size(), 1, "one step")
	doc.history.undo()
	check_eq(doc.to_json(), before, "undo restores")
	doc.history.redo()
	check_eq(doc.to_json(), after, "redo re-applies")


func test_noop_gesture_records_nothing() -> void:
	var doc := _doc()
	doc.edit("Paint", func() -> void: doc.apply_brush(MapDocument.Brush.PAINT, Vector2(4, 4), 2.0, 1.0, 0))
	check(not doc.history.can_undo(), "painting the same terrain is not a step")


func test_lower_smooth_flatten() -> void:
	var doc := _doc()
	doc.edit("Lower", func() -> void: doc.apply_brush(MapDocument.Brush.LOWER, Vector2(16, 16), 4.0, 1.0))
	check(doc.map.vertex_height(Vector2i(8, 8)) < 0, "lowered")
	var low := doc.map.vertex_height(Vector2i(8, 8))
	doc.edit("Smooth", func() -> void: doc.apply_brush(MapDocument.Brush.SMOOTH, Vector2(16, 16), 4.0, 1.0))
	check(doc.map.vertex_height(Vector2i(8, 8)) > low, "smoothing pulls the pit up")
	doc.set_flatten_from(Vector2(2, 2))
	doc.edit("Flatten", func() -> void:
		for i in 6:
			doc.apply_brush(MapDocument.Brush.FLATTEN, Vector2(16, 16), 4.0, 1.0))
	check_eq(doc.map.vertex_height(Vector2i(8, 8)), 0, "flattened to the picked height")


func test_place_move_delete_undo() -> void:
	var doc := _doc()
	doc.begin_edit("Place")
	var id := doc.add_object("doodads", {"doodad": "pebble", "x": 3.0, "y": 3.0})
	doc.commit_edit()
	doc.edit("Move", func() -> void: doc.move_object(id, Vector2(10.02, 11.0)))
	check_eq(doc.object(id)["x"], 10.0, "moved and snapped to 0.05")
	doc.edit("Delete", func() -> void: doc.delete_objects([id]))
	check(doc.object(id).is_empty(), "deleted")
	doc.history.undo()
	check_eq(doc.object(id)["x"], 10.0, "undo delete")
	doc.history.undo()
	check_eq(doc.object(id)["x"], 3.0, "undo move")
	doc.history.undo()
	check(doc.object(id).is_empty(), "undo place")


func test_camp_moves_and_deletes_its_creeps() -> void:
	var doc := _doc()
	var camp := doc.add_object("creep_camps", {"x": 10.0, "y": 10.0, "guard_radius": 4.0})
	var creep := doc.add_object("units", {"unit": "ant_soldier", "owner": -1, "x": 11.0, "y": 10.0, "camp": camp})
	doc.move_object(camp, Vector2(14, 10))
	check_eq(doc.object(creep)["x"], 15.0, "creep followed")
	doc.delete_objects([camp])
	check(doc.object(creep).is_empty(), "creep deleted with camp")


func test_tunnel_link_and_unlink() -> void:
	var doc := _doc()
	var a := doc.add_object("buildings", {"building": "neutral_burrow_entrance", "owner": -1, "x": 2.0, "y": 2.0})
	var b := doc.add_object("buildings", {"building": "neutral_burrow_entrance", "owner": -1, "x": 20.0, "y": 20.0})
	var c := doc.add_object("buildings", {"building": "neutral_burrow_entrance", "owner": -1, "x": 2.0, "y": 20.0})
	doc.link_tunnel(a, b)
	check_eq(doc.map.tunnel_exit(a)["id"], b, "a -> b")
	check_eq(doc.object(a)["tunnel_id"], doc.object(b)["tunnel_id"], "shared tunnel id")
	doc.link_tunnel(a, c)
	check(not doc.object(b).has("linked_to"), "old partner unlinked")
	check_eq(doc.map.tunnel_exit(c)["id"], a, "c -> a")
	doc.delete_objects([c])
	check(not doc.object(a).has("tunnel_id"), "deleting an end unlinks the other")
	check(doc.problems({"units": {}, "buildings": {"neutral_burrow_entrance": true}, "factions": {}}).is_empty(),
		"map stays valid: %s" % [doc.problems({"buildings": {"neutral_burrow_entrance": true}})])


func test_start_locations_and_selection() -> void:
	var doc := _doc()
	doc.set_selection([-1])
	doc.edit("Start", func() -> void: doc.move_object(-1, Vector2(30, 30)))
	check_eq(doc.object(-1)["x"], 30.0, "start moved")
	doc.edit("Delete", func() -> void: doc.delete_objects([-2]))
	check_eq(doc.map.start_locations.size(), 1, "start deleted")
	check(doc.problems({}).size() >= 1, "missing start reported")
	doc.history.undo()
	check_eq(doc.map.start_locations.size(), 2, "undo restores start")
