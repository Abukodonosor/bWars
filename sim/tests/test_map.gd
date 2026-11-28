extends "test_case.gd"

const H = preload("helpers.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const DataLoader = preload("res://sim/data_loader.gd")

const TINY := "res://sim/tests/map_fixtures/tiny.json"
const STARTS := {"ants": {"resources": {"food": 100}, "buildings": ["ant_hive"], "units": [{"id": "ant_worker", "count": 3}]}}


func _tiny() -> MapData:
	return MapData.load_file(ProjectSettings.globalize_path(TINY))


func test_loads_fixture_map() -> void:
	var m := _tiny()
	check(m.is_valid(), "valid: %s" % [m.errors])
	check_eq(m.width, 12, "width")
	check_eq(m.terrain_types.size(), 3, "terrain types")
	check_eq(m.terrain.size(), 144, "terrain cells")
	check_eq(m.heights.size(), 169, "height vertices")
	check_eq(m.vertex_height(Vector2i(4, 3)), 12, "vertex height")
	check_eq(m.units[0]["camp"], 5, "ids are ints after JSON floats")


func test_to_dict_round_trip() -> void:
	var m := _tiny()
	var d := m.to_dict()
	var again: MapData = MapData.from_dict(d)
	check(again.is_valid(), "re-read valid: %s" % [again.errors])
	check_eq(JSON.stringify(again.to_dict()), JSON.stringify(d), "stable round trip")


func test_terrain_queries() -> void:
	var m := _tiny()
	var water := Vector2(5.0, 11.0)   # row 5 is water
	check_eq(m.terrain_type_at(water)["id"], "water", "water row")
	check(not m.is_passable(water, "ground"), "ground units cannot cross water")
	check(m.is_passable(water, "air"), "flyers can")
	check(not m.is_diggable(Vector2(23.0, 23.0)), "rock is not diggable")
	check(m.is_diggable(Vector2(1.0, 1.0)), "ground is diggable")
	check(not m.is_passable(Vector2(-1.0, 1.0), "air"), "outside the map")
	check(is_equal_approx(m.height_at(Vector2(8.0, 6.0)), 1.2), "height in world units at a vertex")


func test_tunnel_exit() -> void:
	var m := _tiny()
	check_eq(m.tunnel_exit(3).get("id"), 4, "3 -> 4")
	check_eq(m.tunnel_exit(4).get("id"), 3, "4 -> 3")
	check(m.tunnel_exit(1).is_empty(), "a resource is not a tunnel")


func test_rejects_broken_maps() -> void:
	var d := _tiny().to_dict()
	d["terrain"][2] = "00x"
	d["buildings"].pop_back()
	d["units"][0]["owner"] = 0
	d["resources"][1]["id"] = 1
	var m: MapData = MapData.from_dict(d)
	var text := "\n".join(m.errors)
	check(text.contains("terrain: row 2"), "short terrain row")
	check(text.contains("tunnel 1: needs exactly 2"), "unpaired tunnel")
	check(text.contains("must be neutral"), "owned creep")
	check(text.contains("duplicate object id 1"), "duplicate id")


func test_check_against_data() -> void:
	var m := _tiny()
	var ok := m.check_against({"units": {"ant_soldier": true}, "buildings": {"ant_hive": true}, "factions": {"ants": true}})
	check(ok.is_empty(), "refs ok: %s" % [ok])
	m.units[0]["unit"] = "giant_squid"
	var bad := m.check_against({"units": {}, "buildings": {"ant_hive": true}, "factions": {"ants": true},
			"tunnel_buildings": {}})
	check_eq(bad.size(), 3, "unknown unit + two non-tunnel entrances: %s" % [bad])


func test_ground_objects_on_water_are_reported() -> void:
	var m := _tiny()
	m.units[0]["y"] = 11.0   # row 5 is water
	var ids := {"units": {"ant_soldier": true}, "buildings": {"ant_hive": true}, "factions": {"ants": true}}
	var errs := m.check_against(ids)
	check(errs.size() == 1 and errs[0].contains("units 6: on water"), "creep in water: %s" % [errs])
	ids["air_units"] = {"ant_soldier": true}
	check(m.check_against(ids).is_empty(), "flyers may hover over water")


func test_populate_world() -> void:
	var m := _tiny()
	var w := World.new(H.fixture_data(), 1, 2)
	var res := MapSetup.populate(w, m, {0: "ants"}, STARTS)
	check(res["errors"].is_empty(), "no errors: %s" % [res["errors"]])
	check_eq(w.count_units(0, "ant_worker"), 3, "p0 start workers")
	check_eq(w.count_units(1, "ant_worker"), 3, "p1 start workers (faction fixed by map)")
	check_eq(w.count_units(-1, "ant_soldier"), 1, "neutral creep")
	check_eq(w.players[0]["food"], 100, "start resources")
	var ids: Dictionary = res["entity_ids"]
	check_eq(ids.size(), 5, "map objects with sim entities")
	var node := w.get_entity(ids[2])
	check_eq(node.kind, Entity.Kind.RESOURCE, "resource node")
	check_eq(node.resource_amount, 400, "amount")
	check_eq(node.position, H.at(16, 21), "position in fixed point")


func test_populate_is_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var w := World.new(H.fixture_data(), 7, 2)
		MapSetup.populate(w, _tiny(), {0: "ants"}, STARTS)
		w.run(50)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same map, same hash")


func test_populate_skips_unknown_ids() -> void:
	var m := _tiny()
	m.units[0]["unit"] = "giant_squid"
	var w := World.new(H.fixture_data(), 1, 2)
	var res := MapSetup.populate(w, m, {0: "bees"}, STARTS)
	check_eq(res["errors"].size(), 2, "unknown unit and unknown faction: %s" % [res["errors"]])


func test_shipped_maps_load_with_game_data() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "data valid: %s" % [data.errors])
	var maps_dir := ProjectSettings.globalize_path("res://").path_join("../maps").simplify_path()
	var starts := MapSetup.read_faction_starts(DataLoader.default_data_dir())
	var n := 0
	for f in DirAccess.get_files_at(maps_dir):
		if f.get_extension() != "json":
			continue
		n += 1
		var m: MapData = MapData.load_file(maps_dir.path_join(f))
		check(m.is_valid(), "%s valid: %s" % [f, m.errors])
		var w := World.new(data, 1, m.players)
		# Every start needs a side: 4/6/8-player maps ship too (ants and spiders alternate).
		var sides := {}
		for p in m.players:
			sides[p] = "ants" if p % 2 == 0 else "spiders"
		var res := MapSetup.populate(w, m, sides, starts)
		check(res["errors"].is_empty(), "%s populates: %s" % [f, res["errors"]])
	check(n >= 1, "at least one shipped map")
