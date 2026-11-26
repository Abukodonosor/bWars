## Base class for one pooled visual effect (see docs/VFX.md).
##
## Lifecycle, driven only by vfx_manager.gd:
##   setup() once when the pool creates the node: build every child here,
##     sized for the quality tier. Nothing is allocated after this.
##   start(ctx) each time it is reused: reset state and play.
##   tick(delta) every frame while active: returns false when finished.
##   stop() when finished or stolen: hide and go back to the pool.
## Subclasses override _build, _start, _update and (optionally) _stop.
extends Node3D

const Kit = preload("res://scripts/vfx/vfx_kit.gd")
const EntityViews = preload("res://scripts/entity_views.gd")

## Table id ("acid_trail") and its table entry (script params).
var effect_id := ""
var params: Dictionary = {}
var priority := 1
## Quality tier this node was built for (VfxQuality.LOW..HIGH).
var quality := 2
var lights_enabled := true
var particle_mul := 1.0

var active := false
## Seconds since start; negative while a start delay is pending.
var age := 0.0
## Seconds until done; INF for effects stopped by an event (auras, buffs).
var lifetime := 1.0
## Fade-out seconds at the end of the lifetime.
var fade_out := 0.3
## Entity the effect follows (-1 = fixed at `position`).
var anchor_id := -1
var anchor_offset := Vector3.ZERO
## Key used by the manager to find keyed effects (buffs, auras, trails).
var key := ""
## Start order, for "steal the oldest".
var serial := 0
var color := Color.WHITE
var radius := 1.0


func setup(id: String, entry: Dictionary, tier: Dictionary, tier_index: int) -> void:
	effect_id = id
	params = entry
	priority = int(entry.get("priority", 1))
	quality = tier_index
	lights_enabled = bool(tier.get("lights", true))
	particle_mul = float(tier.get("particles", 1.0))
	fade_out = float(entry.get("fade_out", 0.3))
	visible = false
	_build()


func start(ctx: Dictionary) -> void:
	active = true
	age = -float(ctx.get("delay", 0.0))
	lifetime = float(ctx.get("duration", params.get("lifetime", 1.0)))
	anchor_id = int(ctx.get("anchor", -1))
	anchor_offset = ctx.get("offset", Vector3.ZERO)
	color = ctx.get("color", Color.WHITE)
	radius = float(ctx.get("radius", params.get("radius", 1.0)))
	key = str(ctx.get("key", ""))
	if ctx.has("pos"):
		position = ctx["pos"]
	visible = age >= 0.0
	_start(ctx)


## Returns false once the effect has finished.
func tick(delta: float) -> bool:
	var was_waiting := age < 0.0
	age += delta
	if age < 0.0:
		return true
	if was_waiting:
		visible = true
		_on_delay_done()
	_update(delta)
	return age < lifetime


## Ends a long-lived effect gracefully (fade out over `fade_out`).
func release() -> void:
	if active and age < lifetime - fade_out:
		lifetime = maxf(age, 0.0) + fade_out


func stop() -> void:
	active = false
	visible = false
	key = ""
	anchor_id = -1
	_stop()


## 0..1 alpha for the end-of-life fade (1 while fully alive).
func life_fade() -> float:
	if lifetime == INF:
		return 1.0
	return clampf((lifetime - age) / maxf(fade_out, 0.001), 0.0, 1.0)


## 0..1 progress through the lifetime (0 for endless effects).
func progress() -> float:
	return 0.0 if lifetime == INF else clampf(age / maxf(lifetime, 0.001), 0.0, 1.0)


## Scaled particle amount for this tier (at least 1).
func amount(base: int) -> int:
	return maxi(1, int(round(base * particle_mul)))


## Local y of the terrain under this effect (for decals on airborne effects).
func local_ground() -> float:
	return EntityViews.ground_y(position.x, position.z) - position.y


## OmniLight3D on High, null on tiers without lights.
func make_light(c: Color, energy: float, light_range: float) -> OmniLight3D:
	if not lights_enabled:
		return null
	var l := Kit.light(c, energy, light_range)
	add_child(l)
	return l


func _build() -> void:
	pass


func _start(_ctx: Dictionary) -> void:
	pass


func _on_delay_done() -> void:
	pass


func _update(_delta: float) -> void:
	pass


func _stop() -> void:
	for c in get_children():
		if c is GPUParticles3D:
			(c as GPUParticles3D).emitting = false
