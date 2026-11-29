## Contact between ground units of hostile players (docs/SURROUND.md): each
## is a solid wall for the other. Called by world._pair for an overlapping
## pair instead of the mass-weighted shove: the one that walked (or was
## shoved by its own side) into the contact takes the whole push-out, so no
## crowd can bulldoze or squeeze through an enemy ring, and nobody slides an
## enemy aside. Unpushable bodies (hold position, planted ring members,
## can_be_pushed false) never move; two still bodies split evenly. Neutral
## creeps keep the old mass rules (the caller filters them out).
extends RefCounted

const CollisionDef = preload("collision_def.gd")


static func applies(w, i: int, j: int) -> bool:
	var a: int = w._cown[i]
	var b: int = w._cown[j]
	return a >= 0 and b >= 0 and a != b and not w.allied(a, b) and w._cl[i] == CollisionDef.LAYER_GROUND


## (ox, oy) / d points from j to i; `overlap` is how far they intersect.
static func resolve(w, i: int, j: int, off: Vector2i, d: int, overlap: int) -> void:
	var mu := _share(w, i, j, overlap)
	var mn := overlap - mu
	if mu > 0:
		w._shove_c(i, Vector2i(off.x * mu / d, off.y * mu / d))
	if mn > 0:
		w._shove_c(j, Vector2i(-off.x * mn / d, -off.y * mn / d))


## How much of the overlap unit i takes.
static func _share(w, i: int, j: int, overlap: int) -> int:
	var fixed_i: bool = w._cmass[i] == w.UNPUSHABLE
	var fixed_j: bool = w._cmass[j] == w.UNPUSHABLE
	if fixed_i != fixed_j:
		return 0 if fixed_i else overlap
	var walk_i: bool = (w._cflag[i] & 1) != 0
	var walk_j: bool = (w._cflag[j] & 1) != 0
	if walk_i != walk_j:
		return overlap if walk_i else 0
	var shoved_i: bool = w._cx[i] != w._cx0[i] or w._cy[i] != w._cy0[i]
	var shoved_j: bool = w._cx[j] != w._cx0[j] or w._cy[j] != w._cy0[j]
	if shoved_i != shoved_j:
		return overlap if shoved_i else 0
	return overlap / 2
