extends "res://sim/tests/test_case.gd"

const MapData = preload("res://sim/map_data.gd")
const MapDocument = preload("res://editor/map/map_document.gd")
const JsonIO = preload("res://editor/core/json_io.gd")
const T = preload("helpers.gd")

var _tmp := ""


func cleanup() -> void:
	if not _tmp.is_empty():
		T.remove_tree(_tmp)


func _maps() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(T.Paths.maps_dir()):
		if f.ends_with(".json"):
			out.append(T.Paths.maps_dir().path_join(f))
	return out


## Load + save without edits reproduces every shipped map byte for byte.
func test_shipped_maps_round_trip_through_the_editor() -> void:
	var maps := _maps()
	check(not maps.is_empty(), "maps found")
	for f in maps:
		var doc := MapDocument.new()
		var err := doc.load_file(f)
		check(err.is_empty(), "loads %s: %s" % [f, err])
		check_eq(doc.to_json(), FileAccess.get_file_as_string(f), "round trip %s" % f.get_file())


func test_save_load_after_edits() -> void:
	_tmp = T.temp_dir("mapio")
	var doc := MapDocument.new()
	doc.new_map(16, 12, "fresh")
	doc.edit("raise", func() -> void: doc.apply_brush(MapDocument.Brush.RAISE, Vector2(10, 10), 4.0, 0.5))
	doc.edit("paint", func() -> void: doc.apply_brush(MapDocument.Brush.PAINT, Vector2(20, 6), 3.0, 1.0, 6))
	doc.edit("food", func() -> void: doc.add_object("resources", {"resource": "food", "amount": 900, "x": 5.0, "y": 5.0}))
	var path := _tmp.path_join("fresh.json")
	check_eq(doc.save_file(path), "", "saved")
	check(not doc.history.is_dirty(), "clean after save")
	var again := MapDocument.new()
	check_eq(again.load_file(path), "", "reloads")
	check_eq(again.to_json(), doc.to_json(), "same content")
	check_eq(again.map.width, 16, "width")
	check(again.map.vertex_height(Vector2i(5, 5)) > 0, "raised")
	check_eq(again.map.terrain_type_at(Vector2(20, 6))["id"], "water", "painted water")
	check_eq(again.map.resources[0]["amount"], 900, "object")
	var py_shape: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(py_shape is Dictionary and py_shape["format"] == 1, "plain JSON readers agree")


func test_load_reports_broken_maps() -> void:
	_tmp = T.temp_dir("mapbad")
	var path := _tmp.path_join("bad.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"format": 1, "id": "bad", "width": 8}')
	f.close()
	var doc := MapDocument.new()
	var before := doc.map
	var err := doc.load_file(path)
	check(err.contains("terrain"), "explains: %s" % err)
	check(doc.map == before, "keeps the open map on failure")
