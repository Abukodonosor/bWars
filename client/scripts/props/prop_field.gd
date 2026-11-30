## Ambient props of a map (doodads drawn by client/scripts/props): one
## MultiMeshInstance3D per prop kind and map chunk, so a few thousand props
## cost a few hundred draws and chunks outside the view are culled. Small
## decoration fades out with distance (visibility range LOD); quality tiers
## thin it out (Low also stops the wind sway and big-prop shadows). Blocking
## props (the sim's obstacles) are always drawn. Kinds this does not know go
## back to the caller (the per-node doodad path). Kinds in prop_table.gd are
## built by their family file; older kinds by FAMILIES below. Big prop kit
## families (const LOD) build a half-segment mesh on Low; wall fillers marked
## "detail" are thinned like decoration, but blockers are never thinned, so
## pathing never depends on quality.
extends Node3D

const Stones = preload("prop_stones.gd")
const Mushrooms = preload("prop_mushrooms.gd")
const Plants = preload("prop_plants.gd")
const Litter = preload("prop_litter.gd")
const SHADER = preload("prop_sway.gdshader")
const PropTable = preload("prop_table.gd")

const FAMILIES := [Stones, Mushrooms, Plants, Litter]
## World units per culling chunk.
const CHUNK := 128.0
## Render level -> share of decoration kept.
const KEEP := {"low": 0.35, "med": 0.7, "high": 1.0, "ultra": 1.0}
## Camera distance beyond which decoration fades out.
const DECOR_RANGE := 150.0

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}
## Map theme wind (theme files' "wind"): sway speed and strength.
static var _wind := Vector2(1.3, 1.0)

var drawn := 0


## {big, sway} for a kind this draws, else null.
static func info(kind: String) -> Variant:
	var e: Variant = PropTable.entry(kind)
	if e != null:
		return {"big": bool(e.get("big", false)), "sway": bool(e.get("sway", false))}
	for f: Variant in FAMILIES:
		if f.KINDS.has(kind):
			return f.KINDS[kind]
	return null


static func mesh(kind: String, lod := 0) -> ArrayMesh:
	var key := kind if lod == 0 else "%s@%d" % [kind, lod]
	if not _meshes.has(key):
		var m: ArrayMesh = null
		var fam: Variant = PropTable.family_of(kind)
		if fam != null:
			m = fam.build_lod(kind, lod) if (fam as GDScript).get_script_constant_map().has("LOD") else fam.build(kind)
		else:
			for f: Variant in FAMILIES:
				if f.KINDS.has(kind):
					m = f.build(kind)
		_meshes[key] = m
	return _meshes[key]


static func material(sway: bool) -> ShaderMaterial:
	if not _mats.has(sway):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("sway_amount", _wind.y if sway else 0.0)
		m.set_shader_parameter("wind_speed", _wind.x)
		_mats[sway] = m
	return _mats[sway]


## Wind for soft plants (map themes): `speed` of the sway, `amount` its
## strength (1 = default). Applies to materials made before and after.
static func set_wind(speed: float, amount: float) -> void:
	_wind = Vector2(speed, amount)
	for sway: bool in _mats:
		var m: ShaderMaterial = _mats[sway]
		m.set_shader_parameter("wind_speed", speed)
		m.set_shader_parameter("sway_amount", amount if sway else 0.0)


## One prop as a node, for the editor (editor/map/object_visuals.gd via
## map_theme/props.gd); null for kinds this does not draw.
static func make_node(kind: String) -> Node3D:
	var m := mesh(kind) if info(kind) != null else null
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material(false)
	return mi


## Builds the props of `doodads` on the ground given by `height_at(Vector2)`
## for render `level`; returns the doodads it does not draw.
func build(doodads: Array, height_at: Callable, level: String) -> Array:
	var rest: Array = []
	var groups := {}
	var keep: float = KEEP.get(level, 1.0)
	var lod := 1 if level == "low" else 0
	for i in doodads.size():
		var d: Dictionary = doodads[i]
		var kind := str(d.get("doodad", ""))
		var inf: Variant = info(kind)
		if inf == null or mesh(kind) == null:
			rest.append(d)
			continue
		var blocks := bool(d.get("blocking", false))
		var big: bool = (inf.get("big", false) and not bool(d.get("detail", false))) or blocks
		if not big and _hash01(int(d.get("id", i))) > keep:
			continue
		var p := Vector2(float(d["x"]), float(d["y"]))
		var s := float(d.get("scale", 1.0))
		var xf := Transform3D(Basis(Vector3.UP, -deg_to_rad(float(d.get("facing", 0.0)))).scaled(Vector3.ONE * s),
			Vector3(p.x, height_at.call(p), p.y))
		var key := "%s|%d|%d" % [kind, int(p.x / CHUNK), int(p.y / CHUNK)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(xf)
	for key: String in groups:
		var kind := key.get_slice("|", 0)
		var inf: Dictionary = info(kind)
		var list: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(kind, lod)
		mm.instance_count = list.size()
		for j in list.size():
			mm.set_instance_transform(j, list[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = material(bool(inf.get("sway", false)) and level != "low")
		var big: bool = inf.get("big", false)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big and level != "low" \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not big:
			mmi.visibility_range_end = DECOR_RANGE
			mmi.visibility_range_end_margin = 12.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)
		drawn += list.size()
	return rest


static func _hash01(n: int) -> float:
	return float((n * 2654435761) & 0xFFFFFFFF) / 4294967296.0
