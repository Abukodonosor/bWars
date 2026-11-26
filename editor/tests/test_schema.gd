extends "res://sim/tests/test_case.gd"

const T = preload("helpers.gd")


func _messages(errs: Array[Dictionary]) -> String:
	var out: PackedStringArray = []
	for e in errs:
		out.append("%s: %s" % [e["path"], e["message"]])
	return "\n".join(out)


func test_all_shipped_data_is_valid() -> void:
	var repo: T.DataRepo = T.DataRepo.open(T.Paths.data_dir(), T.schemas())
	check(repo.load_errors.is_empty(), "loads: %s" % [repo.load_errors])
	for t: String in T.DataRepo.EDITABLE:
		var bad := repo.invalid_ids(t)
		check(bad.is_empty(), "%s records valid: %s" % [t, bad])


func test_reports_the_same_errors_as_validate_py() -> void:
	var s := T.schemas()
	var unit := {"id": "Bad Id", "faction": "ants", "hp": 0, "armor": 0, "speed": 2, "cost": {"food": -1},
		"attack": {"dmg": 5, "range": 1, "cooldown": 0}, "mystery": true}
	var text := _messages(s.validate(unit, "unit"))
	check(text.contains("$.id: 'Bad Id' does not match ^[a-z][a-z0-9_]*$"), "pattern: %s" % text)
	check(text.contains("$.hp: 0 is less than minimum 1"), "minimum")
	check(text.contains("$.cost.food: -1 is less than minimum 0"), "additional/defs")
	check(text.contains("$.attack.cooldown: 0 must be greater than 0"), "exclusiveMinimum")
	check(text.contains("$: missing required field 'build_time'"), "required")
	check(text.contains("$: unknown field 'mystery'"), "additionalProperties false")


func test_integer_is_not_float() -> void:
	var s := T.schemas()
	var errs := s.validate({"id": "x", "kind": "aura", "effects": [{"type": "t"}], "cooldown": 0, "mana": 1.5}, "ability")
	check(_messages(errs).contains("$.mana: expected integer, got number"), "1.5 is not an integer")


func test_field_schema_lookup() -> void:
	var s := T.schemas()
	check_eq(s.field_schema("unit", "attack.dmg").get("type"), "number", "nested ref")
	check_eq(s.field_schema("ability", "kind").get("enum"), ["target", "aura", "passive"], "enum")
	check_eq(s.field_schema("unit", "cost.food").get("type"), "integer", "cost entry")


func test_cross_references() -> void:
	var repo: T.DataRepo = T.DataRepo.open(T.Paths.data_dir(), T.schemas())
	var m := repo.get_data("mutation", "mut_ant_worker_to_soldier").duplicate(true)
	m["to_unit"] = "giant_squid"
	var text := _messages(repo.validate_record("mutation", m))
	check(text.contains("$.to_unit: unknown unit id 'giant_squid'"), text)
