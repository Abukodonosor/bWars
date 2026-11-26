## Reads the "collision" block of unit, hero and building data (raw JSON
## dictionaries, world units). The one place that knows the format, shared by
## the sim's DataLoader, the editor and the client debug overlay, so all three
## agree on how big things are. See schema/common.schema.json.
extends RefCounted

const LAYER_GROUND := 0
const LAYER_AIR := 1
const LAYER_BURROWED := 2
const LAYERS := {"ground": LAYER_GROUND, "air": LAYER_AIR, "burrowed": LAYER_BURROWED}

## Fallbacks for incomplete drafts (the editor) and old test data; shipped
## data must define collision (tools/validate.py enforces it).
const FALLBACK_UNIT_RADIUS := 0.5
const FALLBACK_FOOTPRINT := Vector2i(4, 4)


static func _block(d: Dictionary) -> Dictionary:
	var c: Variant = d.get("collision")
	return c if c is Dictionary else {}


static func _num(c: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = c.get(key)
	return float(v) if (v is float or v is int) and float(v) > 0.0 else fallback


## Unit/hero contact radius in world units (legacy top-level "radius" too).
static func unit_radius(d: Dictionary) -> float:
	return _num(_block(d), "radius", _num(d, "radius", FALLBACK_UNIT_RADIUS))


## Relative push weight (worker 1).
static func unit_mass(d: Dictionary) -> float:
	return _num(_block(d), "mass", 1.0)


## "ground" | "air" | "burrowed"; defaults to the unit's movement layer.
static func unit_layer(d: Dictionary) -> String:
	var l: Variant = _block(d).get("layer")
	if l is String and LAYERS.has(l):
		return l
	return "air" if str(d.get("movement", "ground")) == "air" else "ground"


static func can_be_pushed(d: Dictionary) -> bool:
	return bool(_block(d).get("can_be_pushed", true))


## Units default to false, buildings to true.
static func blocks_pathing(d: Dictionary, is_building: bool) -> bool:
	return bool(_block(d).get("blocks_pathing", is_building))


## Building footprint as [w, h] world-unit cells. Old data with a "radius"
## maps to the square that circle used to cover.
static func footprint(d: Dictionary) -> Vector2i:
	var f: Variant = _block(d).get("footprint")
	if f is Array and f.size() == 2 and (f[0] is float or f[0] is int) and (f[1] is float or f[1] is int):
		return Vector2i(maxi(1, int(f[0])), maxi(1, int(f[1])))
	if d.has("radius"):
		var n := maxi(1, roundi(_num(d, "radius", 2.0) * 2.0))
		return Vector2i(n, n)
	return FALLBACK_FOOTPRINT


## Half the larger footprint side: a radius for visuals and rough spacing.
static func footprint_radius(d: Dictionary) -> float:
	var f := footprint(d)
	return maxi(f.x, f.y) / 2.0
