extends "res://sim/tests/test_case.gd"

const JsonIO = preload("res://editor/core/json_io.gd")
const Paths = preload("res://editor/core/paths.gd")
const T = preload("helpers.gd")


func test_keeps_ints_and_floats_apart() -> void:
	var r := JsonIO.parse('{"hp": 120, "speed": 2.0, "neg": -3, "e": 1e-05, "s": "a\\"b\\n", "l": [true, null]}')
	check(r["ok"], "parsed")
	var v: Dictionary = r["value"]
	check(v["hp"] is int, "120 stays int")
	check(v["speed"] is float, "2.0 stays float")
	check_eq(v["neg"], -3, "negative int")
	check_eq(v["s"], "a\"b\n", "escapes")
	check_eq(JsonIO.stringify(v["speed"]), "2.0", "float keeps .0")
	check_eq(JsonIO.stringify(0.85), "0.85", "shortest float text")


func test_reports_parse_errors_with_line() -> void:
	var r := JsonIO.parse('{\n  "a": 1,\n  "b": }')
	check(not r["ok"], "fails")
	check_eq(r["line"], 3, "error line")
	check(not JsonIO.parse('{"a": 1} x')["ok"], "trailing junk")
	check(not JsonIO.parse('[1, 2')["ok"], "unterminated array")


func _walk(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for s in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(s), out)


## Saving an untouched record must not change its file: no churn in git.
func test_every_data_file_round_trips_byte_for_byte() -> void:
	var files: Array[String] = []
	_walk(Paths.data_dir(), files)
	check(files.size() > 20, "found data files")
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		var r := JsonIO.parse(text)
		check(r["ok"], "%s parses" % f)
		if r["ok"]:
			check_eq(JsonIO.stringify(r["value"]) + "\n", text, "round trip of %s" % Paths.relative(f))


func test_map_style_keeps_rows_on_one_line() -> void:
	var row: Array = []
	row.resize(100)
	row.fill(10)
	var s := JsonIO.stringify({"heights": [row, row], "units": [{"id": 1, "x": 2.5}]}, JsonIO.STYLE_MAP)
	check(s.contains("    [10, 10, "), "long number rows stay inline: %s" % s.left(200))
	check(s.contains('{"id": 1, "x": 2.5}'), "small objects inline")
