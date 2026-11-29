## Floating resource glyphs in the world (res_glyphs.gd textures on
## billboards): above a resource node while it is hovered or selected, and
## above an own drop-off while workers carry cargo toward it (one glyph per
## kind on the way). Refreshed every REFRESH seconds from a small sprite
## pool; the cargo scan is skipped on the low quality tier.
extends Node3D

const Entity = preload("res://sim/entity.gd")
const ResGlyphs = preload("res://scripts/ui/res_glyphs.gd")

const REFRESH := 0.2
const POOL := 12
const TEX_PX := 64
const LIFT := 0.55

var _sprites: Array[Sprite3D] = []
## sprite index -> base position (bobbed each frame).
var _base: Array[Vector3] = []
var _age := 0.0
var _clock := 0.0


func update(world, views, player: int, hovered_id: int, delta: float) -> void:
	_clock += delta
	_age -= delta
	if _age <= 0.0:
		_age = REFRESH
		_place(_wanted(world, views, player, hovered_id), views)
	var bob := sin(_clock * 3.0) * 0.08
	for i in _sprites.size():
		if _sprites[i].visible:
			_sprites[i].position = _base[i] + Vector3(0, bob, 0)


## [[entity id, kind, slot]]: slot spreads two glyphs over one building.
func _wanted(world, views, player: int, hovered_id: int) -> Array:
	var out: Array = []
	var ids: Array = [hovered_id]
	ids.append_array(views._selected.keys())
	for id in ids:
		var e: Entity = world.get_entity(id) if id >= 0 else null
		if e != null and e.kind == Entity.Kind.RESOURCE and e.resource_kind in ["food", "minerals"]:
			if not out.any(func(w: Array) -> bool: return w[0] == e.id):
				out.append([e.id, e.resource_kind, 0])
	if _low_quality():
		return out
	var drops: Array[Entity] = []
	var carriers: Array[Entity] = []
	for e: Entity in world.entities():
		if not e.alive or e.owner != player:
			continue
		if e.kind == Entity.Kind.BUILDING and not e.constructing and world.data.buildings[e.type_id].is_dropoff():
			drops.append(e)
		elif e.is_unit() and e.carry_amount > 0 and e.order == Entity.Order.GATHER \
				and e.gather_phase == Entity.GatherPhase.TO_DROPOFF:
			carriers.append(e)
	var seen := {}
	for u in carriers:
		var best: Entity = null
		for d in drops:
			if best == null or u.position.distance_squared_to(d.position) < u.position.distance_squared_to(best.position):
				best = d
		if best != null and not seen.has("%d:%s" % [best.id, u.carry_resource]):
			seen["%d:%s" % [best.id, u.carry_resource]] = true
			out.append([best.id, u.carry_resource, 1 if u.carry_resource == "minerals" else -1])
	return out


func _place(wanted: Array, views) -> void:
	var used := 0
	for w: Array in wanted:
		if used >= POOL:
			break
		var anchor: Variant = views.bar_anchor(w[0])
		if anchor == null or not ResGlyphs.COLORS.has(w[1]):
			continue
		var s := _sprite(used)
		s.texture = ResGlyphs.texture(w[1], TEX_PX)
		_base[used] = (anchor as Vector3) + Vector3(0.45 * int(w[2]), LIFT, 0)
		s.position = _base[used]
		s.visible = true
		used += 1
	for i in range(used, _sprites.size()):
		_sprites[i].visible = false


func _sprite(i: int) -> Sprite3D:
	while _sprites.size() <= i:
		var s := Sprite3D.new()
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.pixel_size = 0.013
		s.no_depth_test = true
		s.shaded = false
		s.render_priority = 10
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(s)
		_sprites.append(s)
		_base.append(Vector3.ZERO)
	return _sprites[i]


func _low_quality() -> bool:
	var q := get_tree().get_first_node_in_group("graphics_quality") if is_inside_tree() else null
	return q != null and str(q.get("quality")) == "low"
