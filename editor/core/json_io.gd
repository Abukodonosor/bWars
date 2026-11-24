## JSON read/write that keeps data files tidy.
##
## Godot's JSON turns every number into a float, so a load/save cycle would
## rewrite "hp": 120 as 120.0 and churn every data file in git. This parser
## keeps ints as ints (no '.', 'e' in the token) and floats as floats, and the
## writer prints them back the way they came, so saving an untouched record
## reproduces its file byte for byte.
##
## Two layouts:
##   STYLE_DATA - Python json.dumps(indent=2) layout, which data/ already uses.
##   STYLE_MAP  - compact: number rows and small objects stay on one line, so a
##                map diff shows the cells and objects that actually changed.
extends RefCounted

const STYLE_DATA := 0
const STYLE_MAP := 1
const MAP_LINE_WIDTH := 160

var _s := ""
var _i := 0
var error := ""
var error_line := 0


## Parses `text`. Returns the value, or null with `error` set.
static func parse(text: String) -> Dictionary:
	var p = new()
	p._s = text
	var v: Variant = null
	p._ws()
	v = p._value()
	if p.error.is_empty():
		p._ws()
		if p._i < p._s.length():
			p._fail("unexpected text after the value")
	if not p.error.is_empty():
		return {"ok": false, "error": p.error, "line": p.error_line}
	return {"ok": true, "value": v}


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "file not found", "line": 0}
	return parse(FileAccess.get_file_as_string(path))


static func write_file(path: String, value: Variant, style: int = STYLE_DATA) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(stringify(value, style) + "\n")
	return OK


static func stringify(value: Variant, style: int = STYLE_DATA) -> String:
	return _write(value, 0, style)


# --- Writer ---

static func _write(v: Variant, depth: int, style: int) -> String:
	var pad := "  ".repeat(depth)
	if v is Array:
		var a: Array = v
		if a.is_empty():
			return "[]"
		if style == STYLE_MAP:
			var line := _one_line(a)
			if _all_numbers(a) or pad.length() + line.length() <= MAP_LINE_WIDTH:
				return line
		var parts: PackedStringArray = []
		for item: Variant in a:
			parts.append(pad + "  " + _write(item, depth + 1, style))
		return "[\n" + ",\n".join(parts) + "\n" + pad + "]"
	if v is Dictionary:
		var d: Dictionary = v
		if d.is_empty():
			return "{}"
		if style == STYLE_MAP and depth > 0:
			var line := _one_line(d)
			if pad.length() + line.length() <= MAP_LINE_WIDTH:
				return line
		var parts: PackedStringArray = []
		for k: Variant in d:
			parts.append(pad + "  " + _quote(str(k)) + ": " + _write(d[k], depth + 1, style))
		return "{\n" + ",\n".join(parts) + "\n" + pad + "}"
	return _scalar(v)


static func _one_line(v: Variant) -> String:
	if v is Array:
		var parts: PackedStringArray = []
		for item: Variant in v:
			parts.append(_one_line(item))
		return "[" + ", ".join(parts) + "]"
	if v is Dictionary:
		if (v as Dictionary).is_empty():
			return "{}"
		var parts: PackedStringArray = []
		for k: Variant in v:
			parts.append(_quote(str(k)) + ": " + _one_line(v[k]))
		return "{" + ", ".join(parts) + "}"
	return _scalar(v)


static func _all_numbers(a: Array) -> bool:
	for item: Variant in a:
		if not (item is int or item is float):
			return false
	return true


static func _scalar(v: Variant) -> String:
	if v == null:
		return "null"
	if v is bool:
		return "true" if v else "false"
	if v is int:
		return str(v)
	if v is float:
		return format_float(v)
	return _quote(str(v))


## Shortest text that reads back as the same float, with ".0" kept on
## integral values (Python repr style).
static func format_float(f: float) -> String:
	if is_nan(f) or is_inf(f):
		return "0.0"
	if f == floorf(f) and absf(f) < 1e15:
		return str(int(f)) + ".0"
	for digits in range(1, 18):
		var s := String.num(f, digits)
		if s.to_float() == f:
			return s
	return str(f)


static func _quote(s: String) -> String:
	var out := "\""
	for c in s:
		match c:
			"\"":
				out += "\\\""
			"\\":
				out += "\\\\"
			"\n":
				out += "\\n"
			"\r":
				out += "\\r"
			"\t":
				out += "\\t"
			_:
				if c.unicode_at(0) < 0x20:
					out += "\\u%04x" % c.unicode_at(0)
				else:
					out += c
	return out + "\""


# --- Parser ---

func _fail(msg: String) -> void:
	if error.is_empty():
		error = msg
		error_line = _s.substr(0, _i).count("\n") + 1


func _ws() -> void:
	while _i < _s.length() and _s[_i] in " \t\r\n":
		_i += 1


func _value() -> Variant:
	if _i >= _s.length():
		_fail("unexpected end of file")
		return null
	var c := _s[_i]
	if c == "{":
		return _object()
	if c == "[":
		return _array()
	if c == "\"":
		return _string()
	if c == "-" or (c >= "0" and c <= "9"):
		return _number()
	for word: String in ["true", "false", "null"]:
		if _s.substr(_i, word.length()) == word:
			_i += word.length()
			return {"true": true, "false": false, "null": null}[word]
	_fail("unexpected character '%s'" % c)
	return null


func _object() -> Dictionary:
	var d := {}
	_i += 1
	_ws()
	if _i < _s.length() and _s[_i] == "}":
		_i += 1
		return d
	while error.is_empty():
		_ws()
		if _i >= _s.length() or _s[_i] != "\"":
			_fail("expected a quoted key")
			break
		var k := _string()
		_ws()
		if _i >= _s.length() or _s[_i] != ":":
			_fail("expected ':' after key")
			break
		_i += 1
		_ws()
		d[k] = _value()
		_ws()
		if _i < _s.length() and _s[_i] == ",":
			_i += 1
		elif _i < _s.length() and _s[_i] == "}":
			_i += 1
			break
		else:
			_fail("expected ',' or '}'")
	return d


func _array() -> Array:
	var a: Array = []
	_i += 1
	_ws()
	if _i < _s.length() and _s[_i] == "]":
		_i += 1
		return a
	while error.is_empty():
		_ws()
		a.append(_value())
		_ws()
		if _i < _s.length() and _s[_i] == ",":
			_i += 1
		elif _i < _s.length() and _s[_i] == "]":
			_i += 1
			break
		else:
			_fail("expected ',' or ']'")
	return a


func _string() -> String:
	_i += 1
	var out := ""
	var start := _i
	while _i < _s.length():
		var c := _s[_i]
		if c == "\"":
			out += _s.substr(start, _i - start)
			_i += 1
			return out
		if c == "\\":
			out += _s.substr(start, _i - start)
			_i += 1
			if _i >= _s.length():
				break
			var e := _s[_i]
			match e:
				"n": out += "\n"
				"t": out += "\t"
				"r": out += "\r"
				"b": out += "\b"
				"f": out += "\f"
				"u":
					out += char(_s.substr(_i + 1, 4).hex_to_int())
					_i += 4
				_: out += e
			_i += 1
			start = _i
			continue
		_i += 1
	_fail("unterminated string")
	return out


func _number() -> Variant:
	var start := _i
	var is_float := false
	if _s[_i] == "-":
		_i += 1
	while _i < _s.length():
		var c := _s[_i]
		if c >= "0" and c <= "9":
			_i += 1
		elif c in ".eE+-":
			is_float = true
			_i += 1
		else:
			break
	var tok := _s.substr(start, _i - start)
	if tok == "-" or not (tok.is_valid_float() or tok.is_valid_int()):
		_fail("bad number '%s'" % tok)
		return 0
	return tok.to_float() if is_float else tok.to_int()
