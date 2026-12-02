## Model table for the centipede and wasp races, the shared-pool heroes, the
## ant and spider roster additions, the other heroes and the neutral creeps
## (docs/CENTIPEDES.md, docs/WASPS.md): spec rows on shared anatomies
## (model_specs_wasps.gd, model_specs_shared.gd), no per-id scripts. A row
## with "base" starts from that unit script's SPEC. Hooked into
## model_registry.gd next to the termite table.
extends RefCounted

const ANATOMY := {
	"ant": "res://scripts/models/ant_anatomy.gd", "larva": "res://scripts/models/larva_anatomy.gd",
	"lacewing": "res://scripts/models/winged_anatomy.gd", "beetle": "res://scripts/models/beetle_anatomy.gd",
}
const UNIT_DIR := "res://scripts/models/units/%s.gd"
const Wasps := preload("res://scripts/models/model_specs_wasps.gd")
const Shared := preload("res://scripts/models/model_specs_shared.gd")
const Combos := preload("res://scripts/models/model_specs_combos.gd")
const Roster := preload("res://scripts/models/model_specs_roster.gd")
const HeroRows := preload("res://scripts/models/model_specs_heroes.gd")
const Creeps := preload("res://scripts/models/model_specs_creeps.gd")
const Props := preload("res://scripts/models/termite_props.gd")
const Extra := preload("res://scripts/models/model_registry_extra.gd")

static var _rows: Dictionary = {}


static func rows() -> Dictionary:
	if _rows.is_empty():
		_rows = Wasps.rows()
		_rows.merge(Shared.rows())
		_rows.merge(Combos.rows())
		_rows.merge(Roster.rows())
		_rows.merge(HeroRows.rows())
		_rows.merge(Creeps.rows())
	return _rows


static func _statics(id: String) -> Array:
	return Wasps.STATICS.get(id, Shared.STATICS.get(id, Combos.STATICS.get(id, [])))


static func has_model(id: String) -> bool:
	return rows().has(id) or is_static(id)


static func is_static(id: String) -> bool:
	return Wasps.STATICS.has(id) or Shared.STATICS.has(id) or Combos.STATICS.has(id)


static func build_static(id: String, team: Color) -> Node3D:
	var row: Array = _statics(id)
	match row[0]:
		"extra":
			return Extra.build_static(row[1], team, "")
		"cocoon":
			return Props.cocoon(row[1], team, float(row[2]))
	return Props.pool(row[1], team, float(row[2]))


## Spec with its key filled in ({} when unknown); "base" rows start from the
## base script's SPEC.
static func spec(id: String) -> Dictionary:
	if not rows().has(id):
		return {}
	var row: Dictionary = rows()[id]
	var s: Dictionary
	if row.has("base"):
		s = ((load(UNIT_DIR % row.base) as GDScript).get("SPEC") as Dictionary).duplicate(true)
		var colors: Dictionary = (s.get("colors", {}) as Dictionary).duplicate()
		colors.merge(row.get("colors", {}), true)
		s.merge(row, true)
		s.colors = colors
	else:
		s = row.duplicate()
	s.key = id
	return s


static func build_unit(_id: String, s: Dictionary, team: Color) -> Node3D:
	if s.has("base"):
		return (load(UNIT_DIR % s.base) as GDScript).call("build", s, team)
	return (load(ANATOMY[s.kind]) as GDScript).call("build", s, team)


static func all_ids() -> PackedStringArray:
	var out := PackedStringArray(rows().keys())
	out.append_array(PackedStringArray(Wasps.STATICS.keys()))
	out.append_array(PackedStringArray(Shared.STATICS.keys()))
	out.append_array(PackedStringArray(Combos.STATICS.keys()))
	return out
