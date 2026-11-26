extends "res://sim/tests/test_case.gd"

const T = preload("helpers.gd")
const Balance = preload("res://editor/core/balance.gd")
const DataLoader = preload("res://sim/data_loader.gd")

var _dirs: Array[String] = []


func cleanup() -> void:
	for d in _dirs:
		T.remove_tree(d)


func _repo() -> T.DataRepo:
	var r := T.temp_repo("data")
	_dirs.append(r.data_dir)
	return r


func test_edit_save_reload_touches_only_that_file() -> void:
	var repo := _repo()
	var before := T.snapshot_tree(repo.data_dir)
	var d := repo.get_data("unit", "ant_soldier").duplicate(true)
	d["hp"] = 400
	d["attack"]["dmg"] = 14.5
	repo.set_record("unit", "ant_soldier", d)
	var res := repo.save()
	check(res["errors"].is_empty(), "saved: %s" % [res["errors"]])
	check_eq(res["written"], ["units/ants/ant_soldier.json"], "only one file written")
	var after := T.snapshot_tree(repo.data_dir)
	for k: String in before:
		if k != "units/ants/ant_soldier.json":
			check_eq(after[k], before[k], "untouched %s" % k)
	var text: String = after["units/ants/ant_soldier.json"]
	check(text.contains('  "hp": 400,\n'), "int stays int")
	check(text.contains('    "dmg": 14.5,\n'), "float written")
	var again: T.DataRepo = T.DataRepo.open(repo.data_dir, T.schemas())
	check_eq(again.get_data("unit", "ant_soldier"), d, "reload equals edit")
	var sim := DataLoader.load_dir(repo.data_dir)
	check(sim.is_valid(), "the game's loader accepts the saved data: %s" % [sim.errors])
	check_eq(sim.units["ant_soldier"].hp, 400, "game sees the new hp")


func test_add_duplicate_delete() -> void:
	var repo := _repo()
	var id := repo.unique_id("ant_soldier")
	check_eq(id, "ant_soldier_2", "unique id")
	var copy := repo.get_data("unit", "ant_soldier").duplicate(true)
	copy["id"] = id
	repo.set_record("unit", id, copy)
	var fresh := repo.template("building", "ant_test_den", "ants")
	repo.set_record("building", "ant_test_den", fresh)
	check(repo.validate_record("building", fresh).is_empty(), "template is valid: %s" % [repo.validate_record("building", fresh)])
	repo.set_record("unit", "yellow_runner", {})
	var res := repo.save()
	check(res["errors"].is_empty(), "saved")
	check(FileAccess.file_exists(repo.data_dir.path_join("units/ants/ant_soldier_2.json")), "duplicate written to faction folder")
	check(FileAccess.file_exists(repo.data_dir.path_join("buildings/ants/ant_test_den.json")), "new building")
	check(not FileAccess.file_exists(repo.data_dir.path_join("units/ants/yellow_runner.json")), "deleted file removed")
	var again: T.DataRepo = T.DataRepo.open(repo.data_dir, T.schemas())
	check(again.has("unit", "ant_soldier_2") and not again.has("unit", "yellow_runner"), "reload agrees")


func test_set_record_returns_old_for_undo() -> void:
	var repo := _repo()
	var old := repo.get_data("mutation", "mut_ant_worker_to_soldier").duplicate(true)
	var changed := old.duplicate(true)
	changed["time"] = 99
	var returned := repo.set_record("mutation", "mut_ant_worker_to_soldier", changed)
	check_eq(returned, old, "old data returned")
	repo.set_record("mutation", "mut_ant_worker_to_soldier", returned)
	repo.save()
	var text := FileAccess.get_file_as_string(repo.data_dir.path_join("mutations/mut_ant_worker_to_soldier.json"))
	check_eq(text, FileAccess.get_file_as_string(T.Paths.data_dir().path_join("mutations/mut_ant_worker_to_soldier.json")),
		"undo then save restores the exact file")


func test_references_and_validation() -> void:
	var repo := _repo()
	check(repo.references_to("ant_chitin_forge").size() >= 1, "forge is used by a mutation")
	var b := repo.get_data("building", "ant_hive").duplicate(true)
	b["produces"].append("nope")
	var errs := repo.validate_record("building", b)
	check(errs.size() == 1 and errs[0]["path"].begins_with("$.produces["), "bad produce id at its index: %s" % [errs])


func test_balance_matches_notes() -> void:
	var repo: T.DataRepo = T.DataRepo.open(T.Paths.data_dir(), T.schemas())
	var m := Balance.unit_metrics(repo, "ant_soldier")
	# docs/BALANCE_NOTES.md: Soldier = worker 50f + mutation 40f/50m.
	check_eq(m["cost"], {"food": 90, "minerals": 50}, "real cost through mutation")
	# Stats come from the data file so balance passes don't break this test.
	var rec: Dictionary = repo.get_data("unit", "ant_soldier")
	var dps := float(rec["attack"]["dmg"]) / float(rec["attack"]["cooldown"])
	check(is_equal_approx(m["dps"], dps), "dps %s vs %s" % [m["dps"], dps])
	check_eq(m["path"], ["ant_worker", "ant_chitin_forge", "ant_soldier"], "mutation path")
	var ehp := float(rec["hp"]) * (1.0 + Balance.ARMOR_FACTOR * float(rec["armor"]))
	check(is_equal_approx(m["ehp"], ehp), "ehp %s vs %s" % [m["ehp"], ehp])
