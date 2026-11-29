## Icons for the HUD: the generated set in assets/icons (tools/icons/generate.py,
## see assets/icons/manifest.json) rasterised at the exact pixel size asked
## for, so a 60 px button and a 24 px buff chip are both crisp. Textures are
## cached per id/state/size. Ids with no generated icon (data added after the
## last generator run) get a procedural icon built from the id, never a blank.
##
##   const IconLibrary = preload("res://scripts/ui/icon_library.gd")
##   button.icon = IconLibrary.icon("ant_soldier")                 # 128 px
##   IconLibrary.icon_sized("queen_formic_spray", "", "disabled", 60)
##   IconLibrary.minimap("spider_nest")                              # 32 px
##   IconLibrary.icon(IconLibrary.buff_icon_id(b.type, b.stat, b.mul_delta + b.add_milli, b.ability_id))
##
## kind is optional: ids are unique across kinds (the generator enforces it),
## so it only steers the look of the procedural fallback. States: normal,
## hover, pressed, disabled, locked (cooldown is a UI overlay, not an icon).
extends RefCounted

const ROOT := "res://assets/icons/"
const MANIFEST_PATH := ROOT + "manifest.json"
const DEFAULT_SIZE := 128
const MINIMAP_SIZE := 32
const STATES: Array[String] = ["normal", "hover", "pressed", "disabled", "locked"]
## Fallback background hue per kind (procedural icons).
const KIND_HUES := {"units": 0.6, "buildings": 0.08, "heroes": 0.12, "abilities": -1.0, "mutations": 0.45,
	"orders": 0.58, "resources": 0.1, "buffs": 0.33, "ui": 0.1}

static var _manifest: Dictionary = {}
static var _loaded := false
static var _cache: Dictionary = {}


## The icon for `id` at 128 px. Unknown ids get a procedural icon.
static func icon(id: String, kind: String = "", state: String = "normal") -> Texture2D:
	return icon_sized(id, kind, state, DEFAULT_SIZE)


## The icon for `id` rasterised at px x px (use the button's size).
static func icon_sized(id: String, kind: String, state: String, px: int) -> Texture2D:
	if not STATES.has(state):
		state = "normal"
	px = clampi(px, 8, 512)
	var key := "%s|%s|%s|%d" % [id, kind, state, px]
	if _cache.has(key):
		return _cache[key]
	var tex := _build(id, kind, state, px)
	_cache[key] = tex
	return tex


## Small flat faction-coloured silhouette for the minimap (units, buildings,
## heroes); falls back to a tiny version of the main icon.
static func minimap(id: String, px: int = MINIMAP_SIZE) -> Texture2D:
	var key := "%s|minimap|%d" % [id, px]
	if _cache.has(key):
		return _cache[key]
	var e := entry(id)
	var tex: Texture2D = null
	if e.has("minimap"):
		tex = _texture(_svg_image(ROOT + str(e["minimap"]), MINIMAP_SIZE, px), ROOT + str(e["minimap"]))
	if tex == null:
		tex = icon_sized(id, "", "normal", px)
	_cache[key] = tex
	return tex


## True when the generated set has an icon for `id` (optionally of `kind`).
static func has_icon(id: String, kind: String = "") -> bool:
	var e := entry(id)
	return not e.is_empty() and (kind.is_empty() or e["kind"] == kind)


## Manifest record: kind, name, file, states, minimap, school/harmful. Empty if unknown.
static func entry(id: String) -> Dictionary:
	return _icons().get(id, {})


static func kind_of(id: String) -> String:
	return str(entry(id).get("kind", ""))


## res:// path of the SVG for id/state, or "" when the set has none.
static func path_of(id: String, state: String = "normal") -> String:
	var e := entry(id)
	if e.is_empty():
		return ""
	if state != "normal" and e["states"].has(state):
		return ROOT + str(e["states"][state])
	return ROOT + str(e["file"])


## Every id in the generated set.
static func ids(kind: String = "") -> Array[String]:
	var out: Array[String] = []
	for id: String in _icons():
		if kind.is_empty() or _icons()[id]["kind"] == kind:
			out.append(id)
	return out


## Buff icon id for an active buff (sim Buff: type, stat, mul_delta + add_milli
## as delta, ability_id). Debuffs and buffs of one stat get different icons.
static func buff_icon_id(type: String, stat: String = "", delta: int = 0, ability_id: String = "") -> String:
	match type:
		"stun":
			return "stun"
		"hot":
			return "regen_up"
		"root":
			return "root"
		"dot":
			return "burn" if ability_id.contains("burn") or ability_id.contains("fire") or ability_id.contains("ember") else "poison"
		"ground_flyer":
			return "grounded"
		"reveal":
			return "reveal"
		"stealth":
			return "stealth"
		"burrow":
			return "burrowed"
		"stat_mod":
			var up := delta >= 0
			match stat:
				"armor":
					return "armor_up" if up else "armor_down"
				"attack_speed":
					return "attack_speed_up" if up else "attack_speed_down"
				"damage":
					return "damage_up" if up else "damage_down"
				"hp_regen", "mana_regen":
					return "regen_up" if up else "regen_down"
				"speed", "gather", "build":
					return "haste" if up else "slow"
	return "unknown"


## Drops every cached texture (after regenerating icons in a running editor).
static func clear_cache() -> void:
	_cache.clear()
	_manifest = {}
	_loaded = false


# --- internals ---

static func _icons() -> Dictionary:
	if not _loaded:
		_loaded = true
		var text := FileAccess.get_file_as_string(MANIFEST_PATH)
		var parsed = JSON.parse_string(text) if not text.is_empty() else null
		_manifest = parsed if parsed is Dictionary else {}
		if _manifest.is_empty():
			push_warning("icon_library: no manifest at %s; every icon is procedural" % MANIFEST_PATH)
	return _manifest.get("icons", {})


static func _build(id: String, kind: String, state: String, px: int) -> Texture2D:
	var e := entry(id)
	if not e.is_empty():
		var path := path_of(id, state)
		var img := _svg_image(path, DEFAULT_SIZE, px)
		# Kinds that ship no file for this state (resources, buffs) get it derived.
		if img != null and state != "normal" and not e["states"].has(state):
			_derive_state(img, state)
		var tex := _texture(img, path)
		if tex != null:
			return tex
	var fb := Image.new()
	if fb.load_svg_from_string(fallback_svg(id, kind if not kind.is_empty() else str(e.get("kind", ""))),
			px / float(DEFAULT_SIZE)) != OK:
		fb = Image.create(px, px, false, Image.FORMAT_RGBA8)
		fb.fill(Color("3a3022"))
	_derive_state(fb, state)
	return ImageTexture.create_from_image(fb)


## Source SVG rasterised at px (works headless and in a fresh clone with no
## import cache). Null when the source is not readable (exported game).
static func _svg_image(path: String, base: int, px: int) -> Image:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load_svg_from_string(FileAccess.get_file_as_string(path), px / float(base)) != OK:
		return null
	return img


## Image -> texture; in an exported build the SVG source is gone and only the
## imported texture exists, so load that instead.
static func _texture(img: Image, path: String) -> Texture2D:
	if img != null:
		return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func _derive_state(img: Image, state: String) -> void:
	if state == "normal":
		return
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			match state:
				"hover":
					c = c.lightened(0.16)
				"pressed":
					c = c.darkened(0.3)
				"disabled", "locked":
					var l := c.get_luminance()
					c = Color(l, l, l, c.a).lerp(c, 0.1).darkened(0.35 if state == "disabled" else 0.5)
			img.set_pixel(x, y, c)


## Deterministic procedural icon for an id the set does not know: the usual
## bevelled frame, a hue and gem shape derived from the id's hash.
static func fallback_svg(id: String, kind: String = "") -> String:
	var h: int = id.hash() & 0x7fffffff
	var hue: float = KIND_HUES.get(kind, -1.0)
	if hue < 0.0:
		hue = (h % 360) / 360.0
	var light := Color.from_hsv(hue, 0.45, 0.8).to_html(false)
	var dark := Color.from_hsv(hue, 0.7, 0.14).to_html(false)
	var gem := Color.from_hsv(fmod(hue + 0.5 + ((h >> 9) % 40) / 400.0, 1.0), 0.6, 0.95).to_html(false)
	var sides := 3 + (h >> 4) % 5
	var rot := float((h >> 12) % 60)
	var pts := PackedStringArray()
	var inner := PackedStringArray()
	for i in sides:
		var a := deg_to_rad(rot - 90.0 + 360.0 * i / sides)
		pts.append("%.1f,%.1f" % [64 + cos(a) * 34, 64 + sin(a) * 34])
		inner.append("%.1f,%.1f" % [64 + cos(a) * 18, 64 + sin(a) * 18])
	return ('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128"><defs>'
		+ '<linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f4dc96"/>'
		+ '<stop offset="0.5" stop-color="#8a6420"/><stop offset="1" stop-color="#a8803a"/></linearGradient>'
		+ '<radialGradient id="bg" cx="0.5" cy="0.42" r="0.72"><stop offset="0" stop-color="#%s"/>' % light
		+ '<stop offset="1" stop-color="#%s"/></radialGradient>' % dark
		+ '<linearGradient id="gem" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/>'
		+ '<stop offset="0.35" stop-color="#%s"/><stop offset="1" stop-color="#101010"/></linearGradient></defs>' % gem
		+ '<rect width="128" height="128" rx="12" fill="#1c120a"/>'
		+ '<rect x="3.5" y="3.5" width="121" height="121" rx="9" fill="url(#gold)"/>'
		+ '<rect x="9" y="9" width="110" height="110" rx="6" fill="#0a0604"/>'
		+ '<rect x="12" y="12" width="104" height="104" rx="4" fill="url(#bg)"/>'
		+ '<polygon points="%s" fill="url(#gem)" stroke="#0b0705" stroke-width="3" stroke-linejoin="round"/>' % " ".join(pts)
		+ '<polygon points="%s" fill="#ffffff" fill-opacity="0.25"/>' % " ".join(inner)
		+ '</svg>')
