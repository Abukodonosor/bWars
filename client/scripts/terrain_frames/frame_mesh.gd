## Mesh builders for the map frames: soft ribbons that follow the ground
## along a polyline (rims, ridges, tracks, slopes) and soft tint patches for
## zones. Widths wobble with a smooth world-space noise and every edge fades
## to transparent, so frames read as worn earth, roots and moss, never as
## drawn lines. All frames go into one vertex-coloured surface (one draw).
extends RefCounted

const Styles = preload("frame_styles.gd")

## Height above the ground (world units) against z-fighting.
const LIFT := 0.08


static func begin() -> Dictionary:
	return {"v": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}


## Smooth noise in 0..1 from a world position (visual only, never fed to the sim).
static func wobble(p: Vector2) -> float:
	return 0.5 + 0.25 * sin(p.x * 0.23 + 1.7 * sin(p.y * 0.17)) + 0.25 * cos(p.y * 0.29 + 1.3 * sin(p.x * 0.11))


## Points every `step` world units along the polyline (closing it if asked).
static func resample(pts: PackedVector2Array, closed: bool, step: float) -> PackedVector2Array:
	var src := pts.duplicate()
	if closed and src.size() > 2:
		src.append(src[0])
	var out := PackedVector2Array()
	for i in src.size() - 1:
		var a := src[i]
		var b := src[i + 1]
		var n := maxi(1, int(ceil(a.distance_to(b) / step)))
		for k in n:
			out.append(a.lerp(b, float(k) / n))
	if not src.is_empty():
		out.append(src[src.size() - 1])
	return out


## A band across the polyline: fading outer edges, a core, and for slopes
## darker log rungs, for tracks darker worn ruts, for rims a light outer lip.
static func ribbon(acc: Dictionary, f: Dictionary, pts: PackedVector2Array, height_at: Callable, step: float) -> void:
	var st := Styles.style_of(f)
	var core: Color = st[0]
	var edge: Color = st[1]
	var alpha: float = st[2]
	var kind := str(f.get("type", "track"))
	var half := float(f.get("width", 3.0)) * 0.5
	var line := resample(pts, bool(f.get("closed", false)), step)
	if line.size() < 2:
		return
	# Across the band: offset factor, colour, alpha factor.
	var across := [[-1.35, edge, 0.0], [-0.55, core, 1.0], [0.0, core, 1.0], [0.55, core, 1.0], [1.35, edge, 0.0]]
	if kind == "rim" or kind == "ridge":
		across[3] = [0.75, edge.lightened(0.25), 0.9]  # the light lip on the outer side
	var base: int = (acc["v"] as PackedVector3Array).size()
	var run := 0.0
	for i in line.size():
		var p := line[i]
		var t := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var n := Vector2(-t.y, t.x)
		if i > 0:
			run += p.distance_to(line[i - 1])
		var w := half * (0.75 + 0.5 * wobble(p))
		var fade := minf(1.0, minf(run, _rest(line, i)) / maxf(half, 1.0)) if not bool(f.get("closed", false)) else 1.0
		var shade := 1.0
		if kind == "slope" and fmod(run, 1.8) < 0.5:
			shade = 0.72  # log rungs: small markers down the slope
		for k in across.size():
			var spec: Array = across[k]
			var q := p + n * w * float(spec[0])
			var c: Color = (spec[1] as Color) * shade
			if kind == "track" and k == 2:
				c = c.darkened(0.12 + 0.1 * wobble(p * 3.0))  # the worn rut in the middle
			c.a = alpha * float(spec[2]) * fade
			acc["v"].append(Vector3(q.x, float(height_at.call(q)) + LIFT, q.y))
			acc["c"].append(c)
	var cols := across.size()
	for i in line.size() - 1:
		for k in cols - 1:
			var a := base + i * cols + k
			acc["i"].append_array(PackedInt32Array([a, a + cols, a + 1, a + 1, a + cols, a + cols + 1]))


static func _rest(line: PackedVector2Array, i: int) -> float:
	var d := 0.0
	for k in range(i, line.size() - 1):
		d += line[k].distance_to(line[k + 1])
		if d > 8.0:
			break
	return d


## A soft patch: faint in the middle, strongest near its edge, fading out
## past it, so a base area's limit shows as a ring of moss, sand or dry earth.
static func zone(acc: Dictionary, f: Dictionary, pts: PackedVector2Array, height_at: Callable) -> void:
	var st := Styles.style_of(f)
	var alpha: float = st[2]
	var c0 := Vector2.ZERO
	for p in pts:
		c0 += p
	c0 /= maxf(1.0, pts.size())
	var rings := [[0.0, st[0], 0.35], [0.55, st[0], 0.5], [0.88, st[1], 1.0], [1.08, st[1], 0.0]]
	var base: int = (acc["v"] as PackedVector3Array).size()
	var n := pts.size()
	for r: Array in rings:
		for j in n:
			var q := c0.lerp(pts[j], float(r[0]))
			var c: Color = r[1]
			c.a = alpha * float(r[2]) * (0.8 + 0.4 * wobble(q))
			acc["v"].append(Vector3(q.x, float(height_at.call(q)) + LIFT * 0.5, q.y))
			acc["c"].append(c)
	for ri in rings.size() - 1:
		for j in n:
			var a := base + ri * n + j
			var b := base + ri * n + (j + 1) % n
			acc["i"].append_array(PackedInt32Array([a, a + n, b, b, a + n, b + n]))
