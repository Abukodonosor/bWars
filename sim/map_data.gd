## A map: terrain grid, heightmap and everything placed on it.
##
## This is the one loader for maps/*.json, shared by the sim, the client and
## the editor, so a map that saves in the editor always loads in the game.
## The file format is documented in docs/EDITOR.md and schema/map.schema.json.
##
## Coordinates are world units with the origin at the map's top-left corner:
## x grows right (east), y grows down (south). The sim's y is the client's z.
## Floats are fine here: maps are load-time data, and map_setup.gd converts
## positions to fixed-point before they enter the sim.
##
## MapData is an inheritance chain in sim/map_data/ (300-line rule): map_base
## (consts, fields, queries) <- map_io (read, check, write) <- this script
## (the constructors, which must new() this script). Members resolve as before.
extends "map_data/map_io.gd"


## A blank map filled with the first terrain type at height 0.
static func create(w: int, h: int, map_id: String = "untitled"):
	var m = new()
	m.id = map_id
	m.name = map_id.capitalize()
	m.width = w
	m.height = h
	m.terrain_types = default_terrain_types()
	m.terrain.resize(w * h)
	m.terrain.fill(0)
	m.heights.resize((w + 1) * (h + 1))
	m.heights.fill(0)
	return m


static func load_file(path: String):
	var m = new()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		m.errors.append("%s: cannot open (%s)" % [path, error_string(FileAccess.get_open_error())])
		return m
	if file.get_length() > MAX_FILE_BYTES:
		m.errors.append("%s: file too large" % path)
		return m
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		m.errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return m
	if not json.data is Dictionary:
		m.errors.append("%s: map must be a JSON object" % path)
		return m
	m._read(json.data)
	for i in m.errors.size():
		m.errors[i] = "%s: %s" % [path.get_file(), m.errors[i]]
	return m


static func from_dict(d: Dictionary):
	var m = new()
	m._read(d)
	return m


func is_valid() -> bool:
	return errors.is_empty()
