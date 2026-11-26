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
	world.set_terrain(map.width, map.height, Fixed.from_float(map.cell_size), passable, diggable)
	# Fog of war: one vision cell per map cell, with high ground levels.
	world.vision.set_grid(map.width, map.height, Fixed.from_float(map.cell_size), Vision.levels_from_map(map))
