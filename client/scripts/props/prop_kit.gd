## Mesh builder for the ambient props: merges primitive meshes into one
## ArrayMesh per prop kind with vertex colours, so a kind is one MultiMesh
## draw. Vertex COLOR.a carries the wind sway weight (0 at the ground, up to
## 1 at the tips) and UV2.x the glow; prop_sway.gdshader reads both.
extends RefCounted

## Height (local units) at which a swaying part reaches full sway weight.
const SWAY_HEIGHT := 5.0


static func begin() -> Dictionary:
	return {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
		"uv2": PackedVector2Array(), "i": PackedInt32Array()}


## Appends `prim` moved by `xf`, coloured `color`; `sway` scales the weight.
static func add(acc: Dictionary, prim: PrimitiveMesh, xf: Transform3D, color: Color, glow := 0.0, sway := 0.0) -> void:
	var arr := prim.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var base: int = (acc["v"] as PackedVector3Array).size()
	for k in verts.size():
		var p := xf * verts[k]
		acc["v"].append(p)
		acc["n"].append((xf.basis * norms[k]).normalized())
		var c := color
		c.a = clampf(p.y / SWAY_HEIGHT, 0.0, 1.0) * sway
		acc["c"].append(c)
		acc["uv2"].append(Vector2(glow, 0.0))
	for i in idx:
		acc["i"].append(base + i)


static func finish(acc: Dictionary) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc["v"]
	arrays[Mesh.ARRAY_NORMAL] = acc["n"]
	arrays[Mesh.ARRAY_COLOR] = acc["c"]
	arrays[Mesh.ARRAY_TEX_UV2] = acc["uv2"]
	arrays[Mesh.ARRAY_INDEX] = acc["i"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func at(pos: Vector3, scale_v := Vector3.ONE, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(scale_v), pos)


static func sphere(r: float, segs := 10, rings := 6) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = rings
	return m


static func cyl(top: float, bottom: float, h: float, sides := 8) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m
