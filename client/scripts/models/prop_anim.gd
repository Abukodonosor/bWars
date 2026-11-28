## Root script for static models (buildings, resource nodes): ambient motion
## (pulsing glows, breathing sacs, swaying banners), construction stages,
## damage states, collapse, and the set_team_color() hook.
##
## Buildings are split into two children made by building_kit.gd:
##   Body      the finished structure (grows out of the ground)
##   Scaffold  the faction's building frame (twig poles, silk lines, wax struts)
## Construction:  progress < 0.3  scaffold + a low heap of material
##                0.3 .. 1        body rises inside the scaffold, which fades
##                1               finished, scaffold gone
## Damage (0..1): cracks, charring and embers in the shader, a slight sag,
## smoke when badly hurt.
extends Node3D

const Mat := preload("res://scripts/models/chitin_materials.gd")
const FxParams := preload("res://scripts/models/fx_params.gd")

## Entries: {node, kind: "pulse"|"bob"|"sway"|"spin", amp, speed, phase, rest}.
var motions: Array[Dictionary] = []
var body: Node3D
var scaffold: Node3D
var faction := ""
var _time := 0.0
var _dying := -1.0
var _base_y := 0.0
var _progress := 1.0
var _damage := 0.0
var _smoke_t := 0.0
## Working (training or mutating inside): a slow breathing pulse and glow.
var _working := false
var _work_k := 0.0


func add_motion(node: Node3D, kind: String, amp: float, speed: float, phase := 0.0) -> void:
	motions.append({"node": node, "kind": kind, "amp": amp, "speed": speed, "phase": phase,
		"rest": node.transform})


func set_team_color(color: Color) -> void:
	Mat.retint(self, color)


## 0..1 build progress (see the class comment for the stages).
func set_construction(progress: float) -> void:
	progress = clampf(progress, 0.0, 1.0)
	if is_equal_approx(progress, _progress):
		return
	_progress = progress
	if body == null:
		scale.y = 0.2 + 0.8 * progress
		return
	var grow := smoothstep(0.0, 1.0, inverse_lerp(0.3, 1.0, progress)) if progress >= 0.3 else 0.0
	body.scale = Vector3(lerpf(0.75, 1.0, grow), lerpf(0.12, 1.0, grow), lerpf(0.75, 1.0, grow))
	body.position.y = -0.05 * (1.0 - grow)
	if scaffold != null:
		scaffold.visible = progress < 1.0
		var fade := 1.0 - smoothstep(0.75, 1.0, progress)
		scaffold.scale = Vector3(1.0, maxf(fade, 0.01), 1.0)


func construction() -> float:
	return _progress


## Building busy inside (a unit mutating or training): pulses and glows.
func set_working(on: bool) -> void:
	_working = on


func is_working() -> bool:
	return _working


## 0 = pristine .. 1 = about to fall.
func set_damage(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - _damage) < 0.02:
		return
	_damage = amount
	for gi in find_children("*", "GeometryInstance3D", true, false):
		FxParams.set_param(gi as GeometryInstance3D, "damage", amount)
	# Badly damaged structures sag and lean a little.
	if body != null:
		body.rotation = Vector3(0.0, body.rotation.y, smoothstep(0.5, 1.0, amount) * 0.05)


func damage() -> float:
	return _damage


## Collapse: shudder, sink into the ground and crumble away. Returns the
## seconds until the caller may free it.
func die() -> float:
	if _dying < 0.0:
		_dying = 0.0
		_base_y = position.y
	return 2.6


func _ready() -> void:
	_time = randf() * 10.0
	_merge_static(body)
	_merge_static(scaffold)


## Merges the static parts under `node` into one mesh per material: a
## building is ~40 parts, which would be ~40 draw calls (x cascades) each.
## Animated parts (motions) and lights stay as they are.
func _merge_static(node: Node3D) -> void:
	if node == null:
		return
	var moving := {}
	for m in motions:
		moving[m.node] = true
	var groups := {}   # material -> Array of [mesh, transform]
	var merged: Array[MeshInstance3D] = []
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		# Leaves only: freeing a merged parent would take its children along.
		if _under_motion(mi, node, moving) or mi.mesh == null or mi.mesh.get_surface_count() != 1 \
				or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or mi.get_child_count() > 0:
			continue
		var mat := mi.material_override
		if not groups.has(mat):
			groups[mat] = []
		groups[mat].append([mi.mesh, _relative(mi, node)])
		merged.append(mi)
	if merged.size() < 4:
		return
	for mat in groups:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in groups[mat]:
			st.append_from(p[0], 0, p[1])
		var out := MeshInstance3D.new()
		out.name = "Merged"
		out.mesh = st.commit()
		out.material_override = mat
		node.add_child(out)
	for mi in merged:
		mi.get_parent().remove_child(mi)
		mi.queue_free()


static func _under_motion(n: Node, stop: Node, moving: Dictionary) -> bool:
	var cur := n
	while cur != null and cur != stop:
		if moving.has(cur):
			return true
		cur = cur.get_parent()
	return false


static func _relative(n: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != ancestor and cur != null:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _process(delta: float) -> void:
	_time += delta
	if _dying >= 0.0:
		_dying += delta
		var t := _dying
		position.y = _base_y - smoothstep(0.2, 2.4, t) * 1.2
		position.x = sin(t * 47.0) * 0.06 * clampf(1.0 - t / 1.2, 0.0, 1.0)
		rotation.z = sin(t * 31.0) * 0.03 * clampf(1.0 - t / 1.2, 0.0, 1.0)
		var dis := smoothstep(0.8, 2.5, t)
		for mi in find_children("*", "GeometryInstance3D", true, false):
			FxParams.set_param(mi as GeometryInstance3D, "dissolve", dis)
	if _damage > 0.55 and _dying < 0.0 and is_inside_tree():
		_smoke_t -= delta
		if _smoke_t <= 0.0:
			_smoke_t = lerpf(0.9, 0.3, inverse_lerp(0.55, 1.0, _damage))
			var fx: GDScript = load("res://scripts/fx_burst.gd")
			var h := 1.2 * scale.y
			var p := global_position + Vector3(randf_range(-0.8, 0.8), h, randf_range(-0.8, 0.8)) * Vector3(scale.x, 1, scale.z)
			get_parent().add_child(fx.call("smoke", p, _damage))
	if _working or _work_k > 0.0:
		_work_k = move_toward(_work_k, 1.0 if _working else 0.0, delta * 2.0)
		var pulse := (0.5 + 0.5 * sin(_time * 4.0)) * _work_k
		if body != null and _progress >= 1.0:
			body.scale = Vector3.ONE * (1.0 + pulse * 0.015)
		for gi in find_children("*", "GeometryInstance3D", true, false):
			FxParams.set_param(gi as GeometryInstance3D, "hit_flash", pulse * 0.2)
	for m in motions:
		var n: Node3D = m.node
		var rest: Transform3D = m.rest
		var w: float = sin(_time * m.speed + m.phase) * m.amp
		match m.kind:
			"pulse":
				n.transform = Transform3D(rest.basis.scaled(Vector3.ONE * (1.0 + w)), rest.origin)
			"bob":
				n.transform = Transform3D(rest.basis, rest.origin + Vector3(0, w, 0))
			"sway":
				n.transform = Transform3D(rest.basis * Basis(Vector3.BACK, w), rest.origin)
			"spin":
				n.transform = Transform3D(Basis(Vector3.UP, _time * m.speed + m.phase) * rest.basis, rest.origin)
