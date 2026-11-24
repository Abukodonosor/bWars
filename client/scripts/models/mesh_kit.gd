## Procedural mesh primitives for the stylized insect models.
##
## Everything is built at runtime with SurfaceTool so we need no imported art
## yet. Vertex COLOR.r carries a baked ambient-occlusion term (dark underside,
## dark creases) that the chitin shader multiplies in; that painted-in shading
## is a big part of the hand-painted Reforged look and costs nothing at runtime.
extends RefCounted

## Ring/segment counts: chunky silhouettes read better than dense meshes at RTS
## distance, and smooth normals hide the low count.
const RINGS := 10
const SEGS := 14


## Ellipsoid with an optional radius profile along its local Z axis.
## `profile(t)` gets t in [0,1] (back to front) and returns a radius multiplier,
## which lets one call make eggs, tapered heads or segmented abdomens.
## `ao_floor` is how dark the underside gets (1.0 = no baked AO).
static func ellipsoid(radii: Vector3, profile: Callable = Callable(), ao_floor := 0.55,
		rings := RINGS, segs := SEGS) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array[PackedVector3Array] = []
	for i in rings + 1:
		var v := float(i) / rings              # 0 = back pole, 1 = front pole
		var theta := v * PI
		var z := -cos(theta) * radii.z
		var ring_r := sin(theta)
		if profile.is_valid():
			ring_r *= profile.call(v)
		var row := PackedVector3Array()
		for j in segs + 1:
			var phi := float(j) / segs * TAU
			row.append(Vector3(cos(phi) * ring_r * radii.x, sin(phi) * ring_r * radii.y, -z))
		rows.append(row)
	_grid(st, rows, radii.y, ao_floor)
	st.generate_normals()
	return st.commit()


## Smooth tube through `points` with per-point radii and domed caps. Used for
## legs, antennae and mandibles; the dome caps make joints look like rounded
## chitin rather than cut pipes.
static func tube(points: PackedVector3Array, radii: PackedFloat32Array, segs := 10,
		ao_floor := 0.7, cap_start := true, cap_end := true) -> ArrayMesh:
	var n := points.size()
	assert(n >= 2 and radii.size() == n)
	var frames := _frames(points)
	var rows: Array[PackedVector3Array] = []
	if cap_start:
		_dome(rows, points[0], -frames[0][0], frames[0][1], frames[0][2], radii[0], segs, true)
	for i in n:
		rows.append(_ring(points[i], frames[i][1], frames[i][2], radii[i], segs))
	if cap_end:
		_dome(rows, points[n - 1], frames[n - 1][0], frames[n - 1][1], frames[n - 1][2],
				radii[n - 1], segs, false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var max_r := 0.0
	for r in radii:
		max_r = maxf(max_r, r)
	_grid(st, rows, max_r, ao_floor)
	st.generate_normals()
	return st.commit()


## Catmull-Rom resample so a few control points give a smooth curved tube.
static func smooth_path(ctrl: PackedVector3Array, ctrl_r: PackedFloat32Array,
		per_span := 4) -> Array:
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	var n := ctrl.size()
	for i in n - 1:
		var p0 := ctrl[maxi(i - 1, 0)]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[mini(i + 2, n - 1)]
		for s in per_span:
			var t := float(s) / per_span
			pts.append(p1.cubic_interpolate(p2, p0, p3, t))
			rs.append(lerpf(ctrl_r[i], ctrl_r[i + 1], t))
	pts.append(ctrl[n - 1])
	rs.append(ctrl_r[n - 1])
	return [pts, rs]


## Surface of revolution around +Y from a (radius, height) profile, bottom to
## top. `noise_amp` lumps it up (dirt mounds, rocks); `seed` keeps it stable.
static func lathe(profile: PackedVector2Array, segs := 18, noise_amp := 0.0, seed := 0,
		ao_floor := 0.6) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 1.4
	var rows: Array[PackedVector3Array] = []
	var top := profile[profile.size() - 1].y
	for p in profile:
		var row := PackedVector3Array()
		for j in segs + 1:
			var phi := float(j % segs) / segs * TAU
			var dir := Vector3(cos(phi), 0, -sin(phi))   # clockwise seen from above = outward winding
			var r := p.x
			if noise_amp > 0.0 and p.x > 0.001:
				r *= 1.0 + noise.get_noise_3d(dir.x * 2.0, p.y, dir.z * 2.0) * noise_amp
			row.append(dir * r + Vector3(0, p.y, 0))
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lathe AO is by height: dark at the ground contact, full light at the top.
	for i in rows.size() - 1:
		for j in segs:
			var quad := [rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]]
			var cols := []
			for q: Vector3 in quad:
				var ao := lerpf(ao_floor, 1.0, clampf(q.y / maxf(top * 0.6, 0.001), 0.0, 1.0))
				cols.append(Color(ao, 1, 1))
			_quad(st, quad, cols, true)
	st.generate_normals()
	return st.commit()


## Faceted crystal: n-sided prism with a pointed tip and a short base taper.
## Flat-shaded on purpose so each facet catches light separately.
static func crystal(radius: float, height: float, sides := 6, tip := 0.35) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels := [
		[0.0, 0.75], [height * 0.08, 1.0], [height * (1.0 - tip), 0.92], [height, 0.0]]
	for l in levels.size() - 1:
		var y0: float = levels[l][0]
		var y1: float = levels[l + 1][0]
		var r0: float = levels[l][1] * radius
		var r1: float = levels[l + 1][1] * radius
		for s in sides:
			var a0 := float(s) / sides * TAU
			var a1 := float(s + 1) / sides * TAU
			var q := [Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector3(cos(a1) * r0, y0, sin(a1) * r0),
				Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector3(cos(a0) * r1, y1, sin(a0) * r1)]
			var ao := lerpf(0.6, 1.0, float(l) / 2.0)
			_quad(st, q, [Color(ao, 1, 1), Color(ao, 1, 1), Color(1, 1, 1), Color(1, 1, 1)], false)
	return st.commit()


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


## Emits a quad as two triangles with Godot's clockwise front-face winding.
## Smooth quads leave normals to generate_normals(); flat ones get face normals.
static func _quad(st: SurfaceTool, q: Array, cols: Array, smooth: bool) -> void:
	var order := [0, 2, 1, 0, 3, 2]
	var n := Vector3.ZERO
	if not smooth:
		n = (q[2] - q[0]).cross(q[1] - q[0]).normalized()
		if n == Vector3.ZERO:
			n = (q[3] - q[0]).cross(q[2] - q[0]).normalized()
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
