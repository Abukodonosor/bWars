## Ring counts and the internal grid/quad/frame helpers for mesh_kit.gd.
extends RefCounted

## Ring/segment counts: chunky silhouettes read better than dense meshes at RTS
## distance, and smooth normals hide the low count.
const RINGS := 10
const SEGS := 14


# --- internals ---

## Stitches consecutive rows of equal length into quads, writing AO from the
## local height (underside darker) so every part gets grounded shading.
static func _grid(st: SurfaceTool, rows: Array[PackedVector3Array], half_h: float,
		ao_floor: float) -> void:
	for i in rows.size() - 1:
		var a := rows[i]
		var b := rows[i + 1]
		for j in a.size() - 1:
			var quad := [a[j], a[j + 1], b[j + 1], b[j]]
			var cols := []
			for q: Vector3 in quad:
				var t := clampf(q.y / maxf(half_h, 0.001) * 0.5 + 0.5, 0.0, 1.0)
				cols.append(Color(lerpf(ao_floor, 1.0, smoothstep(0.0, 0.8, t)), 1, 1))
			_quad(st, quad, cols, true)


## Like _grid but AO is measured from each ring's own centre, for lofts whose
## spine is not at y = 0.
static func _grid_centered(st: SurfaceTool, rows: Array[PackedVector3Array], centres: PackedVector3Array,
		half_h: float, ao_floor: float) -> void:
	for i in rows.size() - 1:
		var a := rows[i]
		var b := rows[i + 1]
		var ca := centres[clampi(i - 1, 0, centres.size() - 1)].y
		var cb := centres[clampi(i, 0, centres.size() - 1)].y
		for j in a.size() - 1:
			var quad := [a[j], a[j + 1], b[j + 1], b[j]]
			var cy := [ca, ca, cb, cb]
			var cols := []
			for k in 4:
				var q: Vector3 = quad[k]
				var t := clampf((q.y - cy[k]) / maxf(half_h, 0.001) * 0.5 + 0.5, 0.0, 1.0)
				cols.append(Color(lerpf(ao_floor, 1.0, smoothstep(0.0, 0.8, t)), 1, 1))
			_quad(st, quad, cols, true)


## Emits a quad as two triangles with Godot's clockwise front-face winding.
## Smooth quads leave normals to generate_normals(); flat ones get face normals.
static func _quad(st: SurfaceTool, q: Array, cols: Array, smooth: bool) -> void:
	var order := [0, 2, 1, 0, 3, 2]
	var n := Vector3.ZERO
	if not smooth:
		# Normal of the clockwise front face emitted below.
		n = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
		if n == Vector3.ZERO:
			n = (q[2] - q[0]).cross(q[3] - q[0]).normalized()
	for k in order:
		st.set_color(cols[k])
		if not smooth:
			st.set_normal(n)
		st.add_vertex(q[k])


## Parallel-transport frames (tangent, normal, binormal) along a polyline, so
## tube rings never twist when the path bends.
static func _frames(points: PackedVector3Array) -> Array:
	var n := points.size()
	var out := []
	var prev_normal := Vector3.ZERO
	for i in n:
		var t: Vector3
		if i == 0:
			t = points[1] - points[0]
		elif i == n - 1:
			t = points[i] - points[i - 1]
		else:
			t = points[i + 1] - points[i - 1]
		t = t.normalized()
		var normal: Vector3
		if i == 0:
			var ref := Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			normal = t.cross(ref).normalized()
		else:
			normal = (prev_normal - t * prev_normal.dot(t)).normalized()
		prev_normal = normal
		out.append([t, normal, t.cross(normal).normalized()])
	return out


static func _ring(c: Vector3, nrm: Vector3, bin: Vector3, r: float, segs: int) -> PackedVector3Array:
	var row := PackedVector3Array()
	for j in segs + 1:
		var phi := float(j) / segs * TAU
		row.append(c + (nrm * cos(phi) + bin * sin(phi)) * r)
	return row


## Hemisphere rings capping a tube end; `outward` points away from the tube.
static func _dome(rows: Array[PackedVector3Array], c: Vector3, outward: Vector3, nrm: Vector3,
		bin: Vector3, r: float, segs: int, is_start: bool) -> void:
	var steps := 3
	var tmp: Array[PackedVector3Array] = []
	for k in range(steps, -1, -1):
		var a := float(k) / steps * PI * 0.5   # angle from the tube axis
		tmp.append(_ring(c + outward * r * cos(a), nrm, bin, r * sin(a) + 0.0001, segs))
	# tmp runs equator -> pole; a start cap must run pole -> equator so the
	# ring order (and so the winding) matches the tube body.
	if is_start:
		tmp.reverse()
	rows.append_array(tmp)
