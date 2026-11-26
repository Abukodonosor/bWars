## Base for travelling effects: a head that flies along segments.
## Two drivers, same node:
##  - missile: ctx from/to/flight (+ table "arc" for lobs). Lands by itself.
##  - projectile: the manager calls push(next_pos, seconds) every sim tick and
##    land(pos) on impact. Interpolates between ticks like entity views.
## After landing, the head hides and the trail lingers for table "linger" s.
## Subclasses move their own parts in _on_head(head, velocity) and set
## `_head_visible` parts in _on_land().
extends "res://scripts/vfx/vfx_effect.gd"

var origin := Vector3.ZERO
var landed := false
var _p0 := Vector3.ZERO
var _p1 := Vector3.ZERO
var _seg_t := 0.0
var _seg_len := 0.1
var _arc := 0.0
var _missile := false
var _target_id := -1


func _start(ctx: Dictionary) -> void:
	landed = false
	origin = ctx.get("from", position)
	_p0 = origin
	_p1 = ctx.get("to", origin)
	_seg_t = 0.0
	_missile = ctx.has("flight")
	_seg_len = float(ctx.get("flight", 0.1))
	_arc = float(params.get("arc", 0.0)) if _missile else 0.0
	_target_id = int(ctx.get("target_id", -1))
	# Projectile trails live until land(); missiles until the flight ends.
	lifetime = (_seg_len + float(params.get("linger", 0.4))) if _missile else INF
	position = origin
	_begin(ctx)


## Projectile driver: fly from the current head to `next` over `seconds`.
func push(next: Vector3, seconds: float) -> void:
	if landed:
		return
	_p0 = position
	_p1 = next
	_seg_t = 0.0
	_seg_len = maxf(seconds, 0.01)


## Projectile driver: impact at `at`; the trail lingers, then ends.
func land(at: Vector3) -> void:
	if landed:
		return
	position = at
	_do_land()


func _update(delta: float) -> void:
	if not landed:
		_seg_t = minf(_seg_t + delta, _seg_len)
		var t := _seg_t / _seg_len
		var prev := position
		var head := _p0.lerp(_p1, t)
		if _arc > 0.0:
			head.y += _arc * 4.0 * t * (1.0 - t)
		position = head
		_on_head(head, (head - prev) / maxf(delta, 0.001))
		if _missile and _seg_t >= _seg_len:
			_do_land()
	_tick_trail(delta)


func _do_land() -> void:
	landed = true
	lifetime = maxf(age, 0.0) + float(params.get("linger", 0.4))
	fade_out = float(params.get("linger", 0.4))
	_on_land()


func _begin(_ctx: Dictionary) -> void:
	pass


func _on_head(_head: Vector3, _velocity: Vector3) -> void:
	pass


func _on_land() -> void:
	pass


func _tick_trail(_delta: float) -> void:
	pass
