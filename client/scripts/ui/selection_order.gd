## One order for a mixed selection, shared by Tab (selection.gd) and the
## selection grid, so the frame Tab moves always walks the grid left to
## right: heroes first, then units by tier (low first), then buildings and
## the rest; ties by type id. Inside a type, lowest HP first is left to the
## grid (it sorts entities, Tab sorts types).
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")


## Sort key for a type: [bucket, tier, type id].
static func type_key(world: World, type_id: String) -> Array:
	if world.data.heroes.has(type_id):
		return [0, 0, type_id]
	var u = world.data.units.get(type_id)
	if u != null:
		return [1, u.tier, type_id]
	var b = world.data.buildings.get(type_id)
	return [2, b.tier if b != null and b.get("tier") != null else 0, type_id]


static func less(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


## Distinct type ids of `ids`, in display order.
static func types(world: World, ids: Array[int]) -> Array[String]:
	var out: Array[String] = []
	for id in ids:
		var e: Entity = world.get_entity(id)
		if e != null and not out.has(e.type_id):
			out.append(e.type_id)
	out.sort_custom(func(x: String, y: String) -> bool: return less(type_key(world, x), type_key(world, y)))
	return out


## `ids` grouped by type in display order, each group sorted by HP fraction
## (most hurt first, so the one to pull back is easy to spot): [[type, [ids]], ...].
static func groups(world: World, ids: Array[int]) -> Array:
	var out: Array = []
	for t in types(world, ids):
		var g: Array[int] = []
		for id in ids:
			var e: Entity = world.get_entity(id)
			if e != null and e.type_id == t:
				g.append(id)
		g.sort_custom(func(x: int, y: int) -> bool: return _hp_frac(world, x) < _hp_frac(world, y))
		out.append([t, g])
	return out


static func _hp_frac(world: World, id: int) -> float:
	var e: Entity = world.get_entity(id)
	if e == null or e.kind == Entity.Kind.RESOURCE:
		return 1.0
	return float(e.hp) / maxi(world.max_hp(e), 1)
