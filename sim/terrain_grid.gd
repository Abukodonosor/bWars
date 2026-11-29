## Builds the World's terrain grid (ground pathing and diggability) from an
## editor map. Sampling happens once at match setup, at cell centres, so the
## tick loop only does integer cell lookups.
extends RefCounted

const Fixed = preload("fixed.gd")
const MapData = preload("map_data.gd")
const Vision = preload("vision.gd")


static func apply(world, map: MapData) -> void:
	var passable := PackedByteArray()
	var diggable := PackedByteArray()
	passable.resize(map.width * map.height)
	diggable.resize(map.width * map.height)
	for y in map.height:
		for x in map.width:
			var centre := Vector2((x + 0.5) * map.cell_size, (y + 0.5) * map.cell_size)
			passable[y * map.width + x] = 1 if map.is_passable(centre, "ground") else 0
			diggable[y * map.width + x] = 1 if map.is_diggable(centre) else 0
	_block_props(map, passable)
	world.set_terrain(map.width, map.height, Fixed.from_float(map.cell_size), passable, diggable)
	# Fog of war: one vision cell per map cell, with high ground levels.
	world.vision.set_grid(map.width, map.height, Fixed.from_float(map.cell_size), Vision.levels_from_map(map))


## Blocking doodads (giant rocks, mushroom stems) become blocked cells, like
## cliffs: every cell whose centre is inside the footprint. Footprint = the
## doodad's "footprint" circles ([[x, y, r], ...] in world units, for long
## props such as giant logs), else one circle of "radius", else 0.8 x scale.
static func _block_props(map: MapData, passable: PackedByteArray) -> void:
	for d: Dictionary in map.doodads:
		if not bool(d.get("blocking", false)):
			continue
		var foot: Variant = d.get("footprint")
		if foot is Array and not (foot as Array).is_empty():
			for c: Variant in foot:
				_block_disc(map, passable, Vector2(float(c[0]), float(c[1])), float(c[2]))
		else:
			_block_disc(map, passable, Vector2(float(d["x"]), float(d["y"])),
				float(d.get("radius", 0.8 * float(d.get("scale", 1.0)))))


static func _block_disc(map: MapData, passable: PackedByteArray, at: Vector2, r: float) -> void:
	var c := at / map.cell_size
	var rc := r / map.cell_size
	for y in range(maxi(0, int(c.y - rc) - 1), mini(map.height, int(c.y + rc) + 2)):
		for x in range(maxi(0, int(c.x - rc) - 1), mini(map.width, int(c.x + rc) + 2)):
			if Vector2(x + 0.5, y + 0.5).distance_squared_to(c) <= rc * rc:
				passable[y * map.width + x] = 0
