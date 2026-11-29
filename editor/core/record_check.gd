## Validation of one data-editor record: the schema, then cross-references
## (DataRepo.REFS) and the per-type rules validate.py also checks. Split out
## of data_repo.gd to keep it short.
extends RefCounted

## Faction of a shared-pool hero (validate.py SHARED_FACTION).
const SHARED_FACTION := "any"


## Schema errors plus cross-reference errors for one record, as
## [{"path", "message"}] with paths like "$.attack.dmg".
static func check(repo, data_type: String, data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = repo.schema.validate(data, data_type)
	if not out.is_empty():
		# Cross-refs on a schema-broken record would only add noise.
		return out
	var refs: Dictionary = repo.REFS.get(data_type, {})
	for field: String in refs:
		if not data.has(field):
			continue
		var targets: Array = refs[field]
		var values: Array = data[field] if data[field] is Array else [data[field]]
		for i in values.size():
			var v := str(values[i])
			if field == "faction" and _faction_ref_exempt(repo, data_type, data, v):
				continue
			var found := false
			for t: String in targets:
				found = found or repo.has(t, v)
			if not found:
				var p := "$.%s" % field if not data[field] is Array else "$.%s[%d]" % [field, i]
				out.append({"path": p, "message": "unknown %s id '%s'" % [" or ".join(PackedStringArray(targets)), v]})
	match data_type:
		"mutation":
			# Fusion recipes have inputs/outputs instead of from_unit/to_unit.
			if data.has("from_unit") and data.get("from_unit") == data.get("to_unit"):
				out.append({"path": "$.to_unit", "message": "from_unit and to_unit are the same unit"})
		"building":
			for i in data.get("mutates", []).size():
				var mid: String = data["mutates"][i]
				var m: Dictionary = repo.get_data("mutation", mid)
				if not m.is_empty() and m.get("building") != data.get("id"):
					out.append({"path": "$.mutates[%d]" % i, "message": "mutation '%s' happens in '%s'" % [mid, m.get("building")]})
		"hero":
			var aura: Dictionary = repo.get_data("ability", str(data.get("aura", "")))
			if not aura.is_empty() and aura.get("kind") != "aura":
				out.append({"path": "$.aura", "message": "ability '%s' is not kind aura" % data["aura"]})
		"ability":
			var kind: String = data.get("kind", "")
			if data.has("target") and kind != "target":
				out.append({"path": "$.target", "message": "only allowed for kind 'target'"})
			if data.has("trigger") and kind != "passive":
				out.append({"path": "$.trigger", "message": "only allowed for kind 'passive'"})
	return out


## Faction refs validate.py does not check (keep the two in step): neutral
## for anything but a faction hero (tavern and boss heroes are neutral), and
## a hero's faction still on another branch (pending_faction / depends_on),
## and "any" for a shared-pool hero (hero_pool "shared", every race).
static func _faction_ref_exempt(repo, data_type: String, data: Dictionary, v: String) -> bool:
	if data_type != "hero":
		return v == repo.NEUTRAL
	if v == SHARED_FACTION:
		return data.get("hero_pool") == "shared"
	if v == repo.NEUTRAL:
		return bool(data.get("mercenary", false)) or data.has("hire")
	var pending: bool = bool(data.get("pending_faction", false)) or (data.get("depends_on", []) as Array).has(v)
	return pending and not repo.has("faction", v)
