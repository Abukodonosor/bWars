## The JSON Schema subset from tools/validate.py, ported to GDScript so the
## editor shows exactly the errors CI will report, next to the field that has
## them. Keep the two in step: same keywords, same messages.
##
## Errors are {"path": "$.attack.dmg", "message": "..."}; the data editor
## matches `path` to form fields.
extends RefCounted

const JsonIO = preload("json_io.gd")

## $id -> schema document.
var docs: Dictionary = {}
var load_errors: Array[String] = []


static func load_dir(dir: String):
	var s = new()
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".schema.json"):
			continue
		var r := JsonIO.read_file(dir.path_join(f))
		if not r["ok"]:
			s.load_errors.append("%s: %s" % [f, r["error"]])
			continue
		s.docs[r["value"].get("$id", f)] = r["value"]
	return s


func has_type(data_type: String) -> bool:
	return docs.has("%s.schema.json" % data_type)


func root(data_type: String) -> Dictionary:
	return docs.get("%s.schema.json" % data_type, {})


func base_of(data_type: String) -> String:
	return "%s.schema.json" % data_type


## Follows $ref chains. Returns [schema, base].
func resolve(schema: Dictionary, base: String) -> Array:
	var guard := 0
	while schema.has("$ref") and guard < 16:
		guard += 1
		var ref: String = schema["$ref"]
		var parts := ref.split("#", true, 1)
		var doc_id := parts[0] if not parts[0].is_empty() else base
		var node: Variant = docs.get(doc_id, {})
		if parts.size() > 1:
			for token in parts[1].split("/", false):
				node = (node as Dictionary).get(token, {}) if node is Dictionary else {}
		# Sibling keywords next to $ref (e.g. description) are annotations only.
		var merged: Dictionary = (node as Dictionary).duplicate()
		for k: String in schema:
			if k != "$ref" and not merged.has(k):
				merged[k] = schema[k]
		schema = merged
		base = doc_id
	return [schema, base]


## Schema node for a dotted field path inside a data type ("attack.dmg").
func field_schema(data_type: String, field_path: String) -> Dictionary:
	var r := resolve(root(data_type), base_of(data_type))
	var node: Dictionary = r[0]
	var base: String = r[1]
	for part in field_path.split(".", false):
		var props: Dictionary = node.get("properties", {})
		if props.has(part):
			r = resolve(props[part], base)
		elif node.get("additionalProperties") is Dictionary:
			r = resolve(node["additionalProperties"], base)
		else:
			return {}
		node = r[0]
		base = r[1]
	return node


func validate(value: Variant, data_type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_check(value, root(data_type), base_of(data_type), "$", out)
	return out


func _err(out: Array[Dictionary], path: String, message: String) -> void:
	out.append({"path": path, "message": message})


func _check(v: Variant, schema_v: Variant, base: String, path: String, out: Array[Dictionary]) -> void:
	if schema_v is bool:
		if not schema_v:
			_err(out, path, "not allowed here")
		return
	var schema: Dictionary = schema_v
	if schema.has("$ref"):
		var r := resolve({"$ref": schema["$ref"]}, base)
		_check(v, r[0], r[1], path, out)
	if schema.has("type"):
		var types: Array = schema["type"] if schema["type"] is Array else [schema["type"]]
		var ok := false
		for t: String in types:
			if type_matches(v, t):
				ok = true
		if not ok:
			_err(out, path, "expected %s, got %s" % [" or ".join(PackedStringArray(types)), json_type(v)])
			return
	if schema.has("enum") and not _contains(schema["enum"], v):
		_err(out, path, "%s is not one of %s" % [_repr(v), JsonIO.stringify(schema["enum"])])
	if schema.has("const") and not _same(v, schema["const"]):
		_err(out, path, "must equal %s" % _repr(schema["const"]))
	if type_matches(v, "number"):
		var n := float(v)
		if schema.has("minimum") and n < float(schema["minimum"]):
			_err(out, path, "%s is less than minimum %s" % [_repr(v), _repr(schema["minimum"])])
		if schema.has("maximum") and n > float(schema["maximum"]):
			_err(out, path, "%s is greater than maximum %s" % [_repr(v), _repr(schema["maximum"])])
		if schema.has("exclusiveMinimum") and n <= float(schema["exclusiveMinimum"]):
			_err(out, path, "%s must be greater than %s" % [_repr(v), _repr(schema["exclusiveMinimum"])])
		if schema.has("exclusiveMaximum") and n >= float(schema["exclusiveMaximum"]):
			_err(out, path, "%s must be less than %s" % [_repr(v), _repr(schema["exclusiveMaximum"])])
	if v is String:
		var s: String = v
		if schema.has("minLength") and s.length() < int(schema["minLength"]):
			_err(out, path, "string shorter than %d" % int(schema["minLength"]))
		if schema.has("maxLength") and s.length() > int(schema["maxLength"]):
			_err(out, path, "string longer than %d" % int(schema["maxLength"]))
		if schema.has("pattern") and RegEx.create_from_string(schema["pattern"]).search(s) == null:
			_err(out, path, "%s does not match %s" % [_repr(v), schema["pattern"]])
	if v is Array:
		var a: Array = v
		if schema.has("minItems") and a.size() < int(schema["minItems"]):
			_err(out, path, "needs at least %d item(s), has %d" % [int(schema["minItems"]), a.size()])
		if schema.has("maxItems") and a.size() > int(schema["maxItems"]):
			_err(out, path, "allows at most %d item(s), has %d" % [int(schema["maxItems"]), a.size()])
		if schema.get("uniqueItems", false):
			var seen := {}
			for item: Variant in a:
				var key := JsonIO.stringify(item)
				if seen.has(key):
					_err(out, path, "duplicate item %s" % _repr(item))
				seen[key] = true
		if schema.has("items"):
			for i in a.size():
				_check(a[i], schema["items"], base, "%s[%d]" % [path, i], out)
	if v is Dictionary:
		var d: Dictionary = v
		for req: String in schema.get("required", []):
			if not d.has(req):
				_err(out, path, "missing required field '%s'" % req)
		if schema.has("minProperties") and d.size() < int(schema["minProperties"]):
			_err(out, path, "needs at least %d field(s)" % int(schema["minProperties"]))
		if schema.has("maxProperties") and d.size() > int(schema["maxProperties"]):
			_err(out, path, "allows at most %d field(s)" % int(schema["maxProperties"]))
		var props: Dictionary = schema.get("properties", {})
		for k: Variant in d:
			var child := "%s.%s" % [path, k]
			if schema.has("propertyNames"):
				var name_errs: Array[Dictionary] = []
				_check(str(k), schema["propertyNames"], base, child, name_errs)
				for e in name_errs:
					_err(out, child, "invalid field name (%s)" % e["message"])
			if props.has(k):
				_check(d[k], props[k], base, child, out)
			elif schema.has("additionalProperties"):
				var extra: Variant = schema["additionalProperties"]
				if extra is bool and not extra:
					_err(out, path, "unknown field '%s'" % k)
				else:
					_check(d[k], extra, base, child, out)


static func type_matches(v: Variant, t: String) -> bool:
	match t:
		"object": return v is Dictionary
		"array": return v is Array
		"string": return v is String
		"boolean": return v is bool
		"null": return v == null
		"integer": return v is int
		"number": return v is int or v is float
	return false


static func json_type(v: Variant) -> String:
	for t: String in ["null", "boolean", "integer", "number", "string", "array", "object"]:
		if type_matches(v, t):
			return t
	return type_string(typeof(v))


static func _contains(options: Array, v: Variant) -> bool:
	for o: Variant in options:
		if _same(o, v):
			return true
	return false


## JSON equality: 1 == 1.0, but true != 1.
static func _same(a: Variant, b: Variant) -> bool:
	if (a is bool) != (b is bool):
		return false
	if type_matches(a, "number") and type_matches(b, "number"):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


static func _repr(v: Variant) -> String:
	if v is String:
		return "'%s'" % v
	return JsonIO.stringify(v)
