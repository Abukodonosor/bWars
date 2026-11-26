## Mods (sim/mods.gd): load order, overlay merge, conflicts, the mod set
## hash (same as tools/modkit.py) and loading the shipped base and example
## mods. Temporary mods are written under user://test_mods and removed.
extends "test_case.gd"

const Mods = preload("res://sim/mods.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Rules = preload("res://sim/rules.gd")

const TMP := "user://test_mods"


func _tmp() -> String:
	return ProjectSettings.globalize_path(TMP)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _mod(id: String, extra: Dictionary = {}, files: Dictionary = {}) -> void:
	var m := {"id": id, "name": id, "version": "1.0.0", "author": "t", "description": "d"}
	m.merge(extra, true)
	_write(_tmp().path_join(id).path_join("mod.json"), JSON.stringify(m))
	for rel: String in files:
		_write(_tmp().path_join(id).path_join("data").path_join(rel), JSON.stringify(files[rel]))


func _clean() -> void:
	_rm(_tmp())


func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	DirAccess.remove_absolute(dir)


func _merged(enabled: Array) -> Dictionary:
	var errors: Array = []
	var mods := Mods.discover(_tmp(), errors)
	var order := Mods.load_order(enabled, mods, errors)
	var merged := Mods.merge(order, mods)
	merged["load_errors"] = errors
	merged["order"] = order
	return merged


func _unit(merged: Dictionary, id: String) -> Dictionary:
	for e: Dictionary in merged["entries"]:
		if e["folder"] == "units" and e["id"] == id:
			return e["data"]
	return {}


func _base_with_soldier() -> void:
	_clean()
	_mod("base", {}, {"units/soldier.json": {"id": "soldier", "hp": 100, "armor": 2, "attack": {"dmg": 5, "range": 1}}})


func test_override_merges_over_base() -> void:
	_base_with_soldier()
	_mod("tough", {"overrides": ["units/soldier"]}, {"units/s.json": {"id": "soldier", "hp": 300, "attack": {"dmg": 9}}})
	var m := _merged(["tough"])
	check_eq(m["errors"], [] as Array[String], "no errors")
	var s := _unit(m, "soldier")
	check_eq(int(s["hp"]), 300, "patched field")
	check_eq(int(s["armor"]), 2, "kept field")
	check_eq(s["attack"], {"dmg": 9.0, "range": 1.0}, "nested objects merge")
	_clean()


func test_undeclared_redefinition_is_a_conflict() -> void:
	_base_with_soldier()
	_mod("sneaky", {}, {"units/s.json": {"id": "soldier", "hp": 1}})
	var m := _merged(["sneaky"])
	check((m["errors"] as Array).any(func(e: String) -> bool: return e.contains("conflict: units/soldier")),
		"conflict reported: %s" % [m["errors"]])
	check_eq(int(_unit(m, "soldier")["hp"]), 100, "base kept")
	_clean()


func test_merge_order_is_the_load_order() -> void:
	_base_with_soldier()
	_mod("a", {"overrides": ["units/soldier"]}, {"units/s.json": {"id": "soldier", "hp": 200}})
	_mod("b", {"overrides": ["units/soldier"]}, {"units/s.json": {"id": "soldier", "hp": 400}})
	var ab := _merged(["a", "b"])
	check_eq(int(_unit(ab, "soldier")["hp"]), 400, "later wins")
	check((ab["notes"] as Array).any(func(n: String) -> bool: return n.contains("overridden by both 'a' and 'b'")),
		"double override noted: %s" % [ab["notes"]])
	check_eq(int(_unit(_merged(["b", "a"]), "soldier")["hp"]), 200, "player order decides")
	_clean()


func test_new_definitions_and_requirements() -> void:
	_base_with_soldier()
	_mod("lib", {}, {"units/x.json": {"id": "lib_unit"}})
	_mod("app", {"requires": ["lib"]}, {"modes/m.json": {"id": "app_mode", "name": "App", "order": 1}})
	var m := _merged(["app", "lib"])
	check_eq(m["order"], ["base", "lib", "app"] as Array[String], "requirements load first")
	check(not _unit(m, "lib_unit").is_empty(), "mod adds a unit")
	check_eq(Mods.modes(m).map(func(d: Dictionary) -> String: return d["id"]), ["app_mode"], "mod adds a mode")
	var skipped := _merged(["app"])
	check_eq(skipped["order"], ["base"] as Array[String], "missing requirement skips the mod")
	check((skipped["load_errors"] as Array).any(func(e: String) -> bool: return e.contains("needs lib")), "reported")
	_clean()


func test_data_path_cannot_escape() -> void:
	_clean()
	_mod("evil", {"data_path": "../../data"})
	var errors: Array = []
	var mods := Mods.discover(_tmp(), errors)
	check(not mods.has("evil"), "rejected")
	check(errors.any(func(e: String) -> bool: return e.contains("must stay inside")), "reported: %s" % [errors])
	_clean()


func test_hash_matches_tools_modkit() -> void:
	# The same files hashed by tools/modkit.py (see tools/tests/test_modes_mods.py).
	check_eq("abc".sha256_text().substr(0, 16), "ba7816bf8f01cfea", "sha256 primitive")
	_clean()
	_write(_tmp().path_join("base/mod.json"),
		'{"id": "base", "name": "B", "version": "1.0.0", "author": "t", "description": "d"}')
	_write(_tmp().path_join("base/data/units/u_one.json"), '{"id": "u_one", "hp": 5}')
	_write(_tmp().path_join("extra/mod.json"),
		'{"id": "extra", "name": "E", "version": "2.1.0", "author": "t", "description": "d"}')
	_write(_tmp().path_join("extra/data/units/u_two.json"), '{"id": "u_two", "hp": 7}')
	var errors: Array = []
	var mods := Mods.discover(_tmp(), errors)
	check_eq(Mods.set_hash(["base", "extra"] as Array[String], mods), "54216ba5912ee559", "base + extra")
	check_eq(Mods.set_hash(["base"] as Array[String], mods), "2397ddc28702ffb8", "base alone")
	_write(_tmp().path_join("extra/data/units/u_two.json"), '{"id": "u_two", "hp": 8}')
	check(Mods.set_hash(["base", "extra"] as Array[String], mods) != "54216ba5912ee559", "content changes the hash")
	_clean()


func test_shipped_base_loads_like_the_data_folder() -> void:
	var active := Mods.load_active([])
	check_eq(active["order"], [] as Array[String], "no mods: the loader is a no-op")
	check_eq(active["errors"], [], "no errors")
	var direct := DataLoader.load_dir(DataLoader.default_data_dir())
	var data = active["data"]
	check(data.is_valid(), "valid: %s" % [data.errors])
	check_eq(data.units.keys(), direct.units.keys(), "same units in the same order")
	check_eq(data.buildings.keys(), direct.buildings.keys(), "same buildings")
	check_eq(data.abilities.size(), direct.abilities.size(), "same abilities")
	var ids: Array = active["modes"].map(func(d: Dictionary) -> String: return d["id"])
	check_eq(ids[0], "classic", "classic (the original game) first")
	for id in ["classic", "skirmish_sandbox", "survival", "arena_duel", "gauntlet"]:
		check(ids.has(id), "mode %s" % id)
	check(not (active["maps"] as Array).is_empty(), "base maps listed")
	check_eq(str(active["hash"]), "", "no mod set hash without mods")


func test_example_mod() -> void:
	var active := Mods.load_active(["example_mod"])
	check_eq(active["order"], ["base", "example_mod"] as Array[String], "order")
	check_eq(active["errors"], [], "no errors")
	var data = active["data"]
	check(data.is_valid(), "valid: %s" % [data.errors])
	check(data.units.has("ex_stag_beetle"), "new unit")
	check(data.mutations.has("mut_ex_worker_to_stag_beetle"), "new mutation")
	check_eq(data.units["ant_soldier"].hp, 200, "tweaked soldier")
	check_eq(data.units["ant_soldier"].armor, 2, "rest of the soldier kept")
	var blitz: Array = active["modes"].filter(func(d: Dictionary) -> bool: return d["id"] == "ex_blitz")
	check_eq(blitz.size(), 1, "tweak mode")
	check_eq(Rules.from_mode(blitz[0]).gather_rate_pct, 200, "mode rules readable")
	check(active["hash"] != Mods.load_active([])["hash"], "mod set hash differs from base")
	check_eq(active["hash"], Mods.load_active(["example_mod"])["hash"], "stable hash")
