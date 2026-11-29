## Guard: every unit, hero, hero form, building and neutral id in data has a
## real model (no generic placeholder), and no two ids build an identical
## model. Same check as tests/_model_audit.gd, in the client suite.
extends "res://sim/tests/test_case.gd"

const Audit = preload("_model_audit.gd")
const Library = preload("res://scripts/models/model_library.gd")


func test_every_data_id_has_a_model() -> void:
	var miss: Array[String] = Audit.missing()
	check(miss.is_empty(), "%d ids fall back to the placeholder: %s" % [miss.size(), ", ".join(miss)])


func test_no_two_ids_share_one_model() -> void:
	var seen := {}
	for id in Audit.data_ids():
		var n: Node3D = Library.create(id, Color(0.8, 0.3, 0.2))
		if n == null:
			continue
		var f: String = Audit.fingerprint(n)
		n.free()
		check(not seen.has(f), "%s builds the same model as %s" % [id, seen.get(f, "")])
		seen[f] = id
