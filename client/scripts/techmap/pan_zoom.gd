## Smooth zoom and pan of the tech map's content inside its clipped body:
## wheel / keys / fit / overview jumps set a target, _process eases the
## content's scale and position toward it. Drags move at once.
##
##   var pz := PanZoom.new(); pz.body = body; pz.content = content; add_child(pz)
##   pz.zoom_at(1.15, mouse_pos); pz.fit(content.size); pz.center_on(Vector2(400, 300))
extends Node

signal changed

const ZOOM_MIN := 0.3
const ZOOM_MAX := 1.8
const EASE := 14.0

var body: Control
var content: Control
var zoom := 1.0
var _zoom_to := 1.0
var _pos_to := Vector2.ZERO
## A fit asked for before the body had a size (first frame): done once it has.
var _pending_fit := Vector2.ZERO


func zoom_at(factor: float, pivot: Vector2) -> void:
	var z := clampf(_zoom_to * factor, ZOOM_MIN, ZOOM_MAX)
	var before := (pivot - _pos_to) / _zoom_to
	_zoom_to = z
	_pos_to = pivot - before * z


func pan_by(d: Vector2, smooth := false) -> void:
	_pos_to += d
	if not smooth:
		content.position += d
		changed.emit()


## Moves the view so `p` (content space) is in the middle of the body.
func center_on(p: Vector2) -> void:
	_pos_to = body.size / 2.0 - p * _zoom_to


## Whole content in view (a little margin); `instant` skips the easing.
func fit(extent: Vector2, instant := false) -> void:
	if extent.x <= 0:
		return
	if body.size.x <= 0:
		_pending_fit = extent
		return
	_pending_fit = Vector2.ZERO
	var z := minf(body.size.x / extent.x, body.size.y / extent.y) * 0.97
	_zoom_to = clampf(z, ZOOM_MIN, ZOOM_MAX)
	_pos_to = (body.size - extent * _zoom_to) / 2.0
	if instant:
		zoom = _zoom_to
		_apply(_pos_to)


## Visible part of the content, in content space.
func view_rect() -> Rect2:
	return Rect2(-content.position / zoom, body.size / zoom)


func _process(delta: float) -> void:
	if content == null or not content.is_visible_in_tree():
		return
	if _pending_fit != Vector2.ZERO and body.size.x > 0:
		fit(_pending_fit, true)
	var still := is_equal_approx(zoom, _zoom_to) and content.position.is_equal_approx(_pos_to)
	if still:
		return
	var k := 1.0 - exp(-EASE * delta)
	zoom = lerpf(zoom, _zoom_to, k)
	var pos := content.position.lerp(_pos_to, k)
	if absf(zoom - _zoom_to) < 0.001 and pos.distance_to(_pos_to) < 0.5:
		zoom = _zoom_to
		pos = _pos_to
	_apply(pos)


func _apply(pos: Vector2) -> void:
	content.scale = Vector2(zoom, zoom)
	content.position = pos
	changed.emit()
