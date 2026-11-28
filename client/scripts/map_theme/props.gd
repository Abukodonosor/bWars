## Theme doodads (stalactites, crystals, eggs, wax comb, ...) for the map
## renderer: editor/map/object_visuals.gd falls back here for kinds it does
## not draw itself. Returns null for unknown kinds.
extends RefCounted

const Rock = preload("props_rock.gd")
const Organic = preload("props_organic.gd")


static func make(kind: String) -> Node3D:
	var n: Node3D = Rock.make(kind)
	return n if n != null else Organic.make(kind)
